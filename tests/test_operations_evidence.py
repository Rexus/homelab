"""Private exercise reconciliation using synthetic records, never live endpoints."""

import argparse
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
import check_operations as gate


class OperationsEvidence(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.plan = self.root / "plan.json"
        self.observation = self.root / "observation.json"
        self.files = {}
        self.now = datetime.now(timezone.utc)
        self.p = dict(attempt="exercise-1", owner="operator", source="ca-1-os", approved=True,
                      startedAt=self.ago(180), maxAgeSeconds=120)
        self.o = dict(source=self.p["source"], observedAt=self.ago(1), evidenceSHA256="e" * 64)

    def ago(self, seconds):
        return (self.now - timedelta(seconds=seconds)).isoformat()

    def evaluate(self, plan=None, observation=None):
        self.plan.write_text(json.dumps({**self.p, **(plan or {})}))
        self.observation.write_text(json.dumps({**self.o, "planSHA256": gate.fingerprint(self.plan.read_bytes()),
                                                **(observation or {})}))
        return gate.evaluate(self.plan, self.observation, self.files)

    def producer(self):
        self.files = {k: self.root / k for k in ("workflow", "markers", "received", "restored")}
        receipt = json.dumps(dict(workflow_id=42, request_sha256="a" * 64)).encode()
        self.files["workflow"].write_bytes(receipt)
        batch, _ = runpy.run_path(str(gate.SHARED / "log-evidence.py"))["generate"](
            argparse.Namespace(source=self.p["source"], count=2, output=self.files["markers"]))
        markers = self.files["markers"].read_bytes()
        self.files["received"].write_bytes(markers * 2)
        self.files["restored"].write_bytes(markers)
        self.p.update(kind="logging", markerRun=batch["run_id"], markersSHA256=batch["sha256"],
                      generation="g2", requestSHA256="a" * 64, prior=None, requester="producer",
                      receiver="log-1", auditRequired=False)
        self.o.update(generation="g2", workflowSHA256=gate.fingerprint(receipt),
                      review=dict(workflowId="42", approver="reviewer", approved=True, authorityVerified=True),
                      state="SUCCESS", issuedLeafSHA256="b" * 64, installedLeafSHA256="b" * 64,
                      observedLeafSHA256="b" * 64, authenticatedStream=self.p["source"], receiver="log-1",
                      durableIssuerState=True, earlyEvidenceRetained=True, installationPermitted=True,
                      peerAndScopeVerified=True, originalRetained=True, isolatedRestore=True,
                      receivedSHA256=gate.fingerprint(markers * 2), restoredSHA256=gate.fingerprint(markers))

    def test_initial_and_renewed_producer(self):
        self.producer()
        result = self.evaluate()
        self.assertEqual(result["findings"]["received"], {"unique": 2, "duplicates": 2})
        self.assertEqual(result["controlWriteAcceptance"], "unassessed")
        self.p["prior"] = dict(generation="g1", workflowId=41)
        self.assertEqual(self.evaluate()["status"], "matched")
        for prior in (dict(generation="g2", workflowId=41), dict(generation="g1", workflowId="42")):
            with self.assertRaises(gate.Rejected):
                self.evaluate(plan=dict(prior=prior))

    def test_no_marker_substitute_for_approval_issuance_or_receipt(self):
        self.producer()
        with self.assertRaisesRegex(gate.Rejected, "independent-control-receipt-required"):
            self.evaluate(plan=dict(auditRequired=True))
        for change in (dict(review={**self.o["review"], "approver": "producer"}),
                       dict(review={**self.o["review"], "workflowId": 15}),
                       dict(state="PENDING"), dict(earlyEvidenceRetained=False),
                       dict(installedLeafSHA256="c" * 64), dict(authenticatedStream="other")):
            with self.subTest(change=change), self.assertRaises(gate.Rejected):
                self.evaluate(observation=change)

    def test_changed_marker_and_reused_original(self):
        self.producer()
        altered = self.files["restored"].read_bytes().replace(b"synthetic", b"modified")
        self.files["restored"].write_bytes(altered)
        with self.assertRaisesRegex(gate.Rejected, "restored-mismatch"):
            self.evaluate(observation=dict(restoredSHA256=gate.fingerprint(altered)))
        self.files["restored"] = self.files["received"]
        with self.assertRaisesRegex(gate.Rejected, "restore-reuses-original"):
            self.evaluate()

    def test_marker_manifest_cannot_double_as_an_export(self):
        self.producer()
        for key in ("received", "restored"):
            with self.subTest(key=key):
                alias = self.root / (key + "-alias")
                alias.hardlink_to(self.files["markers"])
                with patch.dict(self.files, {key: alias}), self.assertRaisesRegex(
                        gate.Rejected, "export-reuses-manifest"):
                    self.evaluate(observation={key + "SHA256": self.p["markersSHA256"]})

    def write_record(self, key, record):
        path = self.files[key] = self.root / key
        path.write_text(json.dumps(record))
        self.o[key + "SHA256"] = gate.fingerprint(path.read_bytes())

    def handoff(self):
        self.producer()
        scope = dict(issuer="ca-1", auditStream="ca-1-audit", firstUseAt=self.ago(160), firstEventId="evt42")
        self.p.update(kind="handoff", **scope)
        self.o.update(firstProtectedAt=self.ago(32), clocksVerified=True, firstRetained=True, **scope)
        self.write_record("event", dict(issuer=scope["issuer"], source=self.p["source"], attempt=self.p["attempt"],
                                         receiver=self.p["receiver"], eventId=scope["firstEventId"],
                                         receivedAt=self.o["firstProtectedAt"]))
        for key, source in (("journal", self.p["source"]), ("audit", scope["auditStream"])):
            self.write_record(key, dict(issuer=scope["issuer"], attempt=self.p["attempt"], source=source,
                                          origin="os-journal" if key == "journal" else "openxpki-audit",
                                          coveredFrom=scope["firstUseAt"], coveredThrough=self.o["firstProtectedAt"],
                                          readable=True, attested=True, gapFree=True, holdPreserved=True))

    def test_os_audit_only_cannot_account_for_issuer_application_records(self):
        self.handoff()
        audit = json.loads(self.files["audit"].read_bytes())
        for origin in ("os-audit", "os-journal", None):
            self.write_record("audit", {**audit, "origin": origin})
            with self.subTest(origin=origin), self.assertRaisesRegex(gate.Rejected, "audit-coverage-unproven"):
                self.evaluate()

    def test_handoff_matches_both_ranges_and_distinct_event_without_releasing_sources(self):
        self.handoff()
        result = self.evaluate()
        self.assertEqual(result["findings"]["earlyRanges"], "matched")
        self.assertEqual(result["findings"]["firstProtectedEvent"], "matched")
        self.assertEqual(result["findings"]["restored"], {"unique": 2, "duplicates": 0})
        for key in ("sourceRelease", "controlWriteAcceptance", "siteAcceptance"):
            self.assertEqual(result[key], "unassessed")
        self.check_cli(result)

    def check_cli(self, result):
        cmd = [sys.executable, gate.__file__, "--plan", str(self.plan), "--observation", str(self.observation)]
        for key, path in self.files.items():
            cmd.extend(["--" + key, str(path)])
        cli = subprocess.run(cmd, check=True, capture_output=True, text=True)
        self.assertEqual(json.loads(cli.stdout), result)
        self.assertNotIn("ca-1", cli.stdout)

    def test_handoff_needs_issuer_policy_authenticated_source_and_workflow(self):
        self.handoff()
        for field in ("issuer", "firstUseAt", "firstEventId", "auditStream", "auditRequired"):
            with self.subTest(missing=field), self.assertRaises(gate.Rejected):
                self.evaluate(plan={field: None})
        for change in (dict(auditRequired=True), dict(issuer="other"), dict(firstUseAt=self.ago(161)),
                       dict(auditStream="other"), dict(firstEventId="other"), dict(firstProtectedAt=self.ago(33)),
                       dict(clocksVerified=False), dict(firstRetained=False), dict(state="PENDING"),
                       dict(authenticatedStream="other"), dict(receiver="other"), dict(earlyEvidenceRetained=False)):
            with self.subTest(change=change), self.assertRaises(gate.Rejected):
                self.evaluate(observation=change)
        with self.assertRaises(gate.Rejected):
            self.evaluate(plan=dict(auditRequired=True))
        with self.assertRaises(gate.Rejected):
            self.evaluate(dict(auditStream="CA-1-OS"), dict(auditStream="CA-1-OS"))

    def test_handoff_checks_retained_event_even_with_updated_digest(self):
        self.handoff()
        event = json.loads(self.files["event"].read_bytes())
        for change in (dict(attempt="other"), dict(issuer="other"), dict(receiver="other"), dict(source=self.p["auditStream"]),
                       dict(eventId="other"), dict(receivedAt=self.ago(161)), dict(receivedAt=self.ago(0))):
            self.write_record("event", {**event, **change})
            with self.subTest(change=change), self.assertRaises(gate.Rejected):
                self.evaluate(observation=dict(firstProtectedAt=change.get("receivedAt", event["receivedAt"])))

    def test_handoff_rejects_late_gapped_unreadable_or_unheld_ranges(self):
        self.handoff()
        for key in ("journal", "audit"):
            record = json.loads(self.files[key].read_bytes())
            for change in (dict(issuer="other"), dict(attempt="other"), dict(source="other"),
                           dict(coveredFrom=self.ago(159)), dict(coveredThrough=self.ago(33)),
                           dict(coveredThrough=self.ago(0)), dict(readable=False), dict(attested=None),
                           dict(gapFree=False), dict(holdPreserved=False)):
                self.write_record(key, {**record, **change})
                with self.subTest(key=key, change=change), self.assertRaisesRegex(gate.Rejected, "coverage|issuer|wrong-handoff-attempt"):
                    self.evaluate()
            self.write_record(key, record)

    def test_handoff_needs_every_file_and_detects_changes(self):
        self.handoff()
        for key in self.files.copy():
            with patch.dict(self.files), self.subTest(missing=key), self.assertRaises(gate.Rejected):
                del self.files[key]
                self.evaluate()
        for key in ("event", "journal", "audit"):
            with self.subTest(key=key), self.assertRaisesRegex(gate.Rejected, "digest-mismatch"):
                self.evaluate(observation={key + "SHA256": "f" * 64})
        original = gate.reconcile_markers

        def change_audit(*args):
            self.files["audit"].write_text("{}")
            return original(*args)

        with patch.object(gate, "reconcile_markers", change_audit), self.assertRaisesRegex(
                gate.Rejected, "changed-input"):
            self.evaluate()

    def test_handoff_cannot_use_the_same_record_for_two_roles(self):
        self.handoff()
        alias = self.root / "event-alias"
        alias.symlink_to(self.files["event"])
        self.files["journal"] = alias
        with self.assertRaisesRegex(gate.Rejected, "reused-handoff-record"):
            self.evaluate(observation={"journalSHA256": self.o["eventSHA256"]})

    def test_receipt_replaced_during_reconciliation(self):
        self.producer()
        original = gate.reconcile_markers

        def replace_receipt(*args):
            self.files["workflow"].write_text("{}")
            return original(*args)

        with patch.object(gate, "reconcile_markers", replace_receipt), self.assertRaisesRegex(
                gate.Rejected, "changed-input"):
            self.evaluate()

    def selected_stream(self, source, origin, producer):
        self.p["source"] = self.o["source"] = source
        self.producer()
        stream = dict(name=source, kind="security", input="journal")
        if origin != "os-journal":
            self.p["originFile"] = self.o["originFile"] = "/test/issuer.log"
            stream.update(input="files", files=[self.p["originFile"]])
        scope = dict(producer=producer, origin=origin, stream=stream)
        self.p.update(**scope, tier=0, address="192.0.2.1")
        self.o.update(**scope, clocksVerified=True, originVerified=True)
        entry = dict(name=source, kind=stream["kind"], tier=0, address=self.p["address"], tls_dn="CN=" + source)
        self.write_record("catalogue", dict(schema=1, tls_sources=[entry], legacy_udp_sources=[]))

    def replay(self, source="ca-1-os", origin="os-journal"):
        self.selected_stream(source, origin, "ca-1")
        target = dict(approvedPlanAndSla=True, scenario="interruption", affectedService=source,
                      responsibleOwner="collector", procedure="replay", serviceProbe="new-original",
                      protectionProbe="recheck", sla=dict(revision="1", startEvent="loss",
                                                         serviceDeadlineSeconds=60, protectionDeadlineSeconds=90))
        self.p.update(kind="producer", startEventIdentity="fault1", restorationPlan=target)
        self.o.update(wrongPeerDenied=True, wrongOriginDenied=True, substitutionDenied=True,
                      queuePreserved=True, sourceRetained=True, resumedAt=self.ago(60))
        message = "native record from " + origin
        self.o["originMessageSHA256"] = gate.fingerprint(message.encode())
        self.write_record("event", dict(schema="1", source=source, peer_cn=source, source_tier="0",
                                        peer_ip=self.p["address"], transport="tls", raw="<134>1 ... " + message,
                                        message=message, reported_at=self.ago(80), received_at=self.ago(40)))
        self.write_record("protection", dict(attempt=self.p["attempt"], source=source, startEventIdentity="fault1",
                                             observedAt=self.ago(10), replayReconciled=True, gapFree=True,
                                             duplicatesAccounted=True, protectionRechecked=True,
                                             catalogueSHA256=self.o["catalogueSHA256"], eventSHA256=self.o["eventSHA256"],
                                             restoredSHA256=self.o["restoredSHA256"]))
        common = dict(affectedService=source, startEventIdentity="fault1", slaRevision="1", priorMiss=False,
                      verified=True, stillOutstanding=False)
        self.o["incident"] = dict(scenario=target["scenario"], affectedService=source, startEvent="loss",
                                  startEventIdentity="fault1", startedAt=self.ago(100), observedAt=self.o["observedAt"],
                                  service=dict(**common, probe="new-original", verifiedAt=self.ago(40),
                                               evidenceRef=self.o["eventSHA256"]),
                                  protection=dict(**common, probe="recheck", verifiedAt=self.ago(10),
                                                  evidenceRef=self.o["protectionSHA256"]))

    def test_producer_replay_checks_each_source_without_releasing_originals(self):
        root = self.root
        for source, origin in (("ca-1-os", "os-journal"), ("ca-1-audit", "openxpki-audit")):
            with self.subTest(source=source):
                self.root = root / source
                self.root.mkdir()
                self.replay(source, origin)
                result = self.evaluate()
                self.assertEqual(result["findings"]["replayedOriginal"], "matched")
                self.assertEqual(result["findings"]["producerTiming"]["verdict"], "met")
                for key in ("sourceRelease", "controlWriteAcceptance", "siteAcceptance"):
                    self.assertEqual(result[key], "unassessed")
                self.check_cli(result)

    def test_producer_issuer_origin_requires_the_selected_appender(self):
        self.replay("ca-1-audit", "openxpki-audit")
        for change in (dict(origin="os-audit"), dict(originFile="/wrong"), dict(producer="other"),
                       dict(stream={**self.o["stream"], "input": "journal"})):
            with self.subTest(change=change), self.assertRaises(gate.Rejected):
                self.evaluate(observation=change)
        scope = dict(originFile="/var/log/audit/audit.log")
        scope["stream"] = {**self.o["stream"], "files": [scope["originFile"]]}
        with self.assertRaisesRegex(gate.Rejected, "wrong-issuer-appender"):
            self.evaluate(scope, scope)

    def test_producer_refuses_wrong_or_ambiguous_enrollment(self):
        self.replay()
        catalog = json.loads(self.files["catalogue"].read_bytes())
        row = catalog["tls_sources"][0]
        for change in (dict(tls_sources=[]), dict(tls_sources=[row, row]), dict(legacy_udp_sources=[row]),
                       dict(tls_sources=[{**row, "tier": False}]), dict(tls_sources=[{**row, "tls_dn": "CN=other"}])):
            self.write_record("catalogue", {**catalog, **change})
            with self.subTest(change=change), self.assertRaisesRegex(gate.Rejected, "wrong-producer-"):
                self.evaluate()

    def test_markers_cannot_substitute_for_original_from_selected_stream_during_interruption(self):
        self.replay()
        event = json.loads(self.files["event"].read_bytes())
        for change in (dict(source="other"), dict(peer_ip="192.0.2.2"), dict(peer_cn="other"),
                       dict(transport="udp"), dict(source_tier=1), dict(message="changed"), dict(raw="unrelated"),
                       dict(reported_at=self.ago(101)), dict(reported_at=self.ago(60)), dict(received_at=self.ago(61))):
            self.write_record("event", {**event, **change})
            self.o["incident"]["service"]["evidenceRef"] = self.o["eventSHA256"]
            with self.subTest(change=change), self.assertRaisesRegex(gate.Rejected, "wrong-replay"):
                self.evaluate()
        for message in ("logging-acceptance-probe", self.files["markers"].read_text().splitlines()[0]):
            self.write_record("event", {**event, "message": message, "raw": "<134>1 ... " + message})
            with self.assertRaisesRegex(gate.Rejected, "wrong-replayed-original"):
                self.evaluate(observation=dict(originMessageSHA256=gate.fingerprint(message.encode())))

    def test_producer_withholds_unconfirmed_refusals_and_replay_gaps(self):
        self.replay()
        for field in ("queuePreserved", "sourceRetained", "wrongPeerDenied", "wrongOriginDenied",
                      "substitutionDenied", "originVerified", "clocksVerified"):
            with self.subTest(field=field), self.assertRaises(gate.Rejected):
                self.evaluate(observation={field: False})
        with self.assertRaisesRegex(gate.Rejected, "independent-control-receipt-required"):
            self.evaluate(plan=dict(auditRequired=True))
        readback = json.loads(self.files["protection"].read_bytes())
        for change in (dict(gapFree=False), dict(startEventIdentity="other"), dict(eventSHA256="0" * 64),
                       dict(duplicatesAccounted=False), dict(protectionRechecked=False), dict(replayReconciled=False)):
            self.write_record("protection", {**readback, **change})
            self.o["incident"]["protection"]["evidenceRef"] = self.o["protectionSHA256"]
            with self.subTest(change=change), self.assertRaisesRegex(gate.Rejected, "unconfirmed-producer-protection"):
                self.evaluate()

    def test_producer_separate_deadlines_and_history(self):
        self.replay()
        for key in ("service", "protection"):
            sla = self.p["restorationPlan"]["sla"]
            deadline = key + "DeadlineSeconds"
            with patch.dict(sla, {deadline: sla[deadline] - 1}), self.assertRaisesRegex(gate.Rejected, "missed"):
                self.evaluate()
            for change in (dict(priorMiss=True), dict(slaRevision="other"), dict(probe="other")):
                with patch.dict(self.o["incident"][key], change), self.assertRaises(gate.Rejected):
                    self.evaluate()

    def write_lines(self, key, lines):
        path = self.files[key] = self.root / key
        path.write_text("\n".join(lines) + "\n")
        self.o[key + "SHA256"] = gate.fingerprint(path.read_bytes())

    def correlation(self, trust=False):
        if trust:
            self.selected_stream("ca-1-audit", "openxpki-audit", "ca-1")
            owner, decisions = "openxpki", [("issue", "pending"), ("renew", "refused"), ("revoke", "revoked")]
        else:
            self.selected_stream("access-test-os", "os-journal", "access-test")
            owner, decisions = "ssh-issuer", [("challenge", "pending"), ("complete", "issued"), ("complete", "refused")]
            adapter = runpy.run_path(str(gate.SHARED.parent / "ansible/roles/identity_event/files/identity_event.py"))
        selected, messages, originals = [], [], []
        for i, (operation, decision) in enumerate(decisions):
            event = dict(owner=owner, operation=operation, decision=decision,
                         eventId=str(i) * 64, at=int(self.now.timestamp()) - 90 + i)
            message = f"synthetic native line {i}" if trust else adapter["encode_event"](event)
            selected.append({**event, "messageSHA256": gate.fingerprint(message.encode())})
            messages.append(message)
            originals.append(json.dumps(dict(schema="1", source=self.p["source"], peer_cn=self.p["source"],
                                              source_tier="0", transport="tls", peer_ip=self.p["address"],
                                              reported_at=self.ago(60), received_at=self.ago(45),
                                              raw="<134>1 ... " + message, message=message)))
        self.p.update(kind="correlation", expectedEvents=selected,
                      eventKinds=sorted({owner + "." + op for op, _ in decisions}))
        self.o.update(decisionsVerified=True, sanitized=True)
        if trust:
            self.o["issuerReview"] = [dict(row) for row in selected]
        self.write_lines("events", messages)
        self.write_lines("originals", reversed(originals))

    def test_scoped_identity_correlation_accepts_out_of_order_originals_and_reports_no_payload(self):
        self.correlation()
        result = self.evaluate()
        self.check_cli(result)
        self.assertEqual(result["findings"]["matchedEvents"], 3)
        for key in ("sourceRelease", "controlWriteAcceptance", "siteAcceptance"):
            self.assertEqual(result[key], "unassessed")
        for private in ("access-test", "ssh-issuer", "refused", self.p["expectedEvents"][0]["eventId"]):
            self.assertNotIn(private, json.dumps(result))

    def test_issuer_correlation_needs_witnessed_native_outcomes(self):
        self.correlation(trust=True)
        result = self.evaluate()
        self.check_cli(result)
        self.assertEqual(result["findings"]["issuerInterpretation"], "witnessed")
        for change in (dict(owner="other"), dict(eventId="d" * 64), dict(decision="issued"),
                       dict(operation="renew"), dict(messageSHA256="a" * 64)):
            with patch.dict(self.o["issuerReview"][0], change), self.assertRaisesRegex(gate.Rejected, "issuer-decision"):
                self.evaluate()
        # An approval cannot stand in for the disposition of the operation.
        with patch.dict(self.o["issuerReview"][0], decision="approved"), \
                patch.dict(self.p["expectedEvents"][0], decision="approved"), self.assertRaises(gate.Rejected):
            self.evaluate()

    def test_correlation_requires_exact_owner_scope_and_distinct_fresh_events(self):
        self.correlation()
        rows = self.p["expectedEvents"]
        for change in (dict(expectedEvents=[]), dict(expectedEvents=rows + rows[:1]),
                       dict(eventKinds=self.p["eventKinds"][:1]), dict(eventKinds=["ssh-issuer.complete", "other"])):
            with self.subTest(change=change), self.assertRaises(gate.Rejected):
                self.evaluate(plan=change)
        for change in (dict(eventId=rows[1]["eventId"]), dict(at=int(self.now.timestamp()) - 121),
                       dict(at=int(self.now.timestamp()) + 1), dict(decision="refused")):
            with patch.dict(rows[0], change), self.assertRaises(gate.Rejected):
                self.evaluate()
        for flag in ("originVerified", "decisionsVerified", "sanitized", "peerAndScopeVerified", "clocksVerified"):
            with self.subTest(flag=flag), self.assertRaises(gate.Rejected):
                self.evaluate(observation={flag: False})

    def test_correlation_refuses_missing_duplicate_or_substituted_exports(self):
        self.correlation()
        for key in ("events", "originals"):
            lines = self.files[key].read_text().splitlines()
            for changed in (lines[1:], lines + lines[:1], [lines[0].replace("ssh-issuer", "other")] + lines[1:]):
                with self.subTest(key=key), self.assertRaises(gate.Rejected):
                    self.write_lines(key, changed)
                    self.evaluate()
            self.write_lines(key, lines)
        row = json.loads(lines[0])
        for change in (dict(source="other"), dict(peer_ip="192.0.2.90"), dict(transport="udp"),
                       dict(reported_at=self.ago(95)), dict(received_at=self.ago(75))):
            self.write_lines("originals", [json.dumps({**row, **change})] + lines[1:])
            with self.subTest(change=change), self.assertRaises(gate.Rejected):
                self.evaluate()

    def test_unrecognized_or_sensitive_journal_fields_cannot_pass_even_with_matching_hashes(self):
        self.correlation()
        messages = self.files["events"].read_text().splitlines()
        originals = self.files["originals"].read_text().splitlines()
        for change in (dict(uid="private"), dict(decision="issued")):
            message = json.dumps({**json.loads(messages[0]), **change}, sort_keys=True, separators=(",", ":"))
            self.write_lines("events", [message] + messages[1:])
            row = {**json.loads(originals[-1]), "message": message, "raw": "<134>1 ... " + message}
            self.write_lines("originals", originals[:-1] + [json.dumps(row)])
            self.p["expectedEvents"][0].update(messageSHA256=gate.fingerprint(message.encode()))
            with self.assertRaisesRegex(gate.Rejected, "wrong-identity-decision"):
                self.evaluate()

    def independent(self):
        self.p.update(kind="independent", detector="watch", fault="source", detectorWindowSeconds=20,
                      sourceWindowSeconds=30, recipient="duty", incident="i1", deadlineSeconds=50)
        self.o.update(sourceLastAt=self.ago(91), detectorLastAt=self.ago(80), detectedAt=self.ago(60),
                      notice="source", detector="watch", tierOneUnavailable=True, ssoUnavailable=True,
                      independentRoute=True, clocksVerified=True, workingTargetCheck=True, recipient="duty",
                      incident="i1", priorMiss=False, deliveredAt=self.ago(50), acknowledgedAt=self.ago(45),
                      recoveredAt=self.ago(10), progressResumedAt=self.ago(11))

    def test_detector_silence_takes_priority_and_equal_window_is_fresh(self):
        self.independent()
        self.assertEqual(self.evaluate()["findings"]["notice"], "source")
        with self.assertRaises(gate.Rejected):
            self.evaluate(observation=dict(sourceLastAt=self.ago(90)))
        self.o["detectorLastAt"] = self.ago(81)
        with self.assertRaises(gate.Rejected):
            self.evaluate()
        self.assertEqual(self.evaluate(dict(fault="detector"), dict(notice="detector"))["status"], "matched")
        del self.o["sourceLastAt"]
        self.assertEqual(self.evaluate(dict(fault="detector"), dict(notice="detector"))["status"], "matched")

    def test_response_requires_fresh_independent_evidence_and_timely_recovery(self):
        self.independent()
        for change in (dict(recipient="other"), dict(incident="i0"), dict(independentRoute=False),
                       dict(ssoUnavailable=False), dict(progressResumedAt=self.ago(61)), dict(priorMiss=True),
                       dict(acknowledgedAt=self.ago(51)), dict(recoveredAt=self.ago(9))):
            with self.subTest(change=change), self.assertRaises(gate.Rejected):
                self.evaluate(observation=change)

    def test_workload_does_not_infer_delivery(self):
        self.independent()
        self.p.update(kind="workload", signal="demo", scope="lab", notify=False)
        self.o.update(signal="demo", scope="lab", scopedQuery=True, crossScopeDenied=True, replayVerified=True)
        self.assertEqual(self.evaluate()["findings"]["notification"], "unassessed")
        self.assertEqual(self.evaluate(dict(notify=True))["findings"]["notification"], "checked")
        for change in (dict(scope="control"), dict(replayVerified=False), dict(crossScopeDenied=False),
                       dict(observedAt=self.ago(125)), dict(observedAt=self.ago(-30)), dict(source="other")):
            with self.assertRaises(gate.Rejected):
                self.evaluate(observation=change)
        with self.assertRaises(gate.Rejected):
            self.evaluate(dict(notify=True), dict(priorMiss=True))

    def test_cli_withholds_changed_private_plan(self):
        self.independent()
        self.evaluate()
        self.plan.write_text(self.plan.read_text() + "\n")
        cmd = [sys.executable, gate.__file__, "--plan", str(self.plan), "--observation", str(self.observation)]
        result = subprocess.run(cmd, capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(json.loads(result.stdout), {"status": "withheld", "reason": "unbound-observation"})
        self.assertNotIn(str(self.root), result.stdout)


if __name__ == "__main__":
    unittest.main()
