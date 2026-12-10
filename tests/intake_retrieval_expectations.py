"""Synthetic implementation scenarios retained when the legacy model was retired.

These are test inputs and expected observations, not the authoritative architecture.
They preserve the existing real Squid/APT checks without loading a retired model index.
"""

import hashlib


def retrieval_runs():
    # fresh cache, available source, authentic content, permitted destination,
    # accepted, outcome, source requests, verification attempts.
    cases = {
        'RUN-miss': (False, True, True, True, True, 'accepted', 1, 1),
        'RUN-hit-offline': (True, False, True, True, True, 'accepted', 0, 1),
        'RUN-denied': (True, True, True, False, False, 'denied', 0, 0),
        'RUN-source-failure': (False, False, True, True, False, 'source-unavailable', 1, 0),
        'RUN-untrusted': (False, True, False, True, False, 'verification-failed', 1, 1),
        'RUN-cache-untrusted': (True, False, False, True, False, 'verification-failed', 0, 1),
    }
    return {key: {'name': key.removeprefix('RUN-'), 'scenario': key,
                 'inputs': {'clientAllowed': True, 'portAllowed': True,
                            'eligibleFreshResponse': row[0], 'sourceAvailable': row[1],
                            'contentVerified': row[2], 'destinationAllowed': row[3]},
                 'expected': {'accepted': row[4], 'outcome': row[5],
                              'sourceRequests': row[6], 'verificationChecks': row[7]}}
            for key, row in cases.items()}


def product_sources(root):
    inputs = ('tier-2/ansible/roles/cache_proxy/defaults/main.yml',
              'tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2',
              'shared/ansible/roles/baseline/templates/apt-package-policy.conf.j2',
              'tests/test_tier_cache_policy.py', 'tests/apt_repository_fixture.py',
              'tests/test_tier_intake_product.py', 'tests/intake_retrieval_expectations.py')
    return {p: hashlib.sha256((root / p).read_text(encoding='utf-8').encode()).hexdigest()
            for p in inputs}


def compare(runs, report):
    differences = []
    if set(report['runs']) != set(runs):
        differences.append('Measured runs do not cover the implementation scenarios')
    for key in set(report['runs']) & set(runs):
        for field in ('accepted', 'outcome', 'sourceRequests', 'verificationChecks'):
            expected = runs[key]['expected'][field]
            actual = report['runs'][key]['observed'].get(field)
            if type(actual) is not type(expected) or actual != expected:
                differences.append(f'{key}: {field} expected {expected}, observed {actual}')
    return sorted(differences)
