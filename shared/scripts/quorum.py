"""Majority and stricter configured voting floors for projected and observed placement."""

from collections.abc import Mapping, Set

from proxmox_capacity import name

DOMAIN_FIELDS = {"nodes", "externalVote", "externalVoteQualified", "quorum"}


def quorum_retained(configured_votes, required_votes, available_votes):
    """Keep the original denominator even when votes are offline or excluded."""
    return (all(type(value) is int for value in (configured_votes, required_votes, available_votes))
            and configured_votes > 0
            and configured_votes // 2 < required_votes <= available_votes <= configured_votes)


def _distinct(values):
    return (isinstance(values, (Mapping, Set, list, tuple)) and all(name(v) for v in values)
            and len({v.casefold() for v in values}) == len(values))


def voting_report(voting, hosts, *, losses=0, online=None, external_reachable=None):
    """Count one vote per configured in-pool voter and at most one qualified external vote per domain.

    With no observation, test the worst additional host losses from the planned pool.
    During operation, count only the observed online voters and reachable witnesses.
    A nonvoting host cannot substitute for a lost voter.
    """
    if (not isinstance(voting, dict) or "cluster" not in voting or not _distinct(voting)
            or not _distinct(hosts) or type(losses) is not int or losses < 0):
        return None
    pool = set(hosts)
    if online is not None and (not _distinct(online) or not set(online) <= pool):
        return None
    available = pool if online is None else set(online)
    if losses > len(available):
        return None
    planning = online is None and external_reachable is None
    observed = {} if external_reachable is None else external_reachable
    if (not isinstance(observed, dict) or not observed.keys() <= voting.keys()
            or not all(type(value) is bool for value in observed.values())):
        return None
    result = {}
    for domain, group in voting.items():
        if not isinstance(group, dict) or not group.keys() <= DOMAIN_FIELDS:
            return None
        voters = group.get("nodes")
        witness = group.get("externalVote")
        if (not isinstance(voters, list) or not voters or not _distinct(voters) or not set(voters) <= pool
                or type(witness) is not bool or (witness and group.get("externalVoteQualified") is not True)
                or (not witness and observed.get(domain))):
            return None
        reachable = witness and (planning or observed.get(domain) is True)
        # A worst-case set of additional failures removes live voting hosts first.
        remaining = max(0, len(available.intersection(voters)) - losses)
        configured, required, live = len(voters) + int(witness), group.get("quorum"), remaining + int(reachable)
        result[domain] = dict(configuredVotes=configured, requiredVotes=required, availableVotes=live,
                              externalVoteCounted=reachable, retained=quorum_retained(configured, required, live))
    return result


def voting_retained(voting, hosts, *, losses=0, online=None, external_reachable=None):
    report = voting_report(voting, hosts, losses=losses, online=online, external_reachable=external_reachable)
    return bool(report) and all(row["retained"] for row in report.values())
