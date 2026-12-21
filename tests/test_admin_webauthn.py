"""Verify disposable, signed administrator assertions without a browser or security key."""

import base64
import hashlib
import importlib.util
import json
from pathlib import Path
import secrets
import unittest
from urllib.parse import urlsplit

import cbor2
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import ec


MODULE = Path(__file__).resolve().parents[1] / "tier-0/ansible/roles/admin_approval/files/admin_webauthn.py"
SPEC = importlib.util.spec_from_file_location("admin_webauthn", MODULE)
rp = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(rp)


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


class AdminKey:
    """Short-lived stand-in for a reviewed registration. No hardware provenance implied."""

    def __init__(self):
        self.key = ec.generate_private_key(ec.SECP256R1())
        point = self.key.public_key().public_numbers()
        self.cose = {1: 2, 3: -7, -1: 1, -2: point.x.to_bytes(32, "big"), -3: point.y.to_bytes(32, "big")}
        self.credential = dict(id=b64(secrets.token_bytes(32)), public_key=b64(cbor2.dumps(self.cose, canonical=True)),
                               user_handle=b64(secrets.token_bytes(32)))

    def assertion(self, challenge, origin, count=1, *, flags=0x05, rp_id=None, **fields):
        client = dict(type="webauthn.get", challenge=b64(challenge), origin=origin, crossOrigin=False)
        client.update(fields)
        data = json.dumps(client).encode("utf-8")
        rp_hash = hashlib.sha256((rp_id or urlsplit(origin).hostname).encode()).digest()
        auth = rp_hash + bytes([flags]) + count.to_bytes(4, "big")
        signature = self.key.sign(auth + hashlib.sha256(data).digest(), ec.ECDSA(hashes.SHA256()))
        return dict(id=self.credential["id"], rawId=self.credential["id"], type="public-key",
                    authenticatorAttachment="cross-platform", clientExtensionResults={},
                    response=dict(authenticatorData=b64(auth), signature=b64(signature), clientDataJSON=b64(data),
                                  userHandle=self.credential["user_handle"]))


class AdminAssertion(unittest.TestCase):
    def setUp(self):
        self.key = AdminKey()
        self.credential = self.key.credential
        self.challenge = secrets.token_bytes(32)
        self.origin = "https://approve.example.test:8443"

    def verify(self, response, count=0):
        return rp.verify_assertion(self.credential, response, self.challenge, self.origin, count)

    def test_select_one_credential_and_verify_its_assertion(self):
        options = rp.request_options(self.credential, self.challenge, self.origin)
        self.assertEqual(options["challenge"], b64(self.challenge))
        self.assertEqual(options["rpId"], "approve.example.test")
        self.assertEqual(options["allowCredentials"], [{"id": self.credential["id"], "type": "public-key"}])
        self.assertEqual(options["userVerification"], "required")
        self.assertEqual(self.verify(self.key.assertion(self.challenge, self.origin, 9), 3), 9)

    def test_require_the_exact_session_challenge_origin_rp_and_action(self):
        for response in (
            self.key.assertion(secrets.token_bytes(32), self.origin),
            self.key.assertion(self.challenge, self.origin.removesuffix(":8443")),
            self.key.assertion(self.challenge, self.origin, rp_id="example.test"),
            self.key.assertion(self.challenge, self.origin, type="webauthn.create"),
            self.key.assertion(self.challenge, self.origin, crossOrigin=True),
            self.key.assertion(self.challenge, self.origin, topOrigin=self.origin),
        ):
            with self.assertRaises(ValueError):
                self.verify(response)

    def test_require_user_presence_verification_and_no_backup(self):
        for flags in (0x00, 0x01, 0x04, 0x0D, 0x15, 0x1D, 0x45, 0x85):
            with self.subTest(flags=flags), self.assertRaises(ValueError):
                self.verify(self.key.assertion(self.challenge, self.origin, flags=flags))

    def test_counter_must_advance(self):
        for previous, current in ((0, 0), (1, 0), (1, 1), (2, 1), (-1, 1), (False, 1), (2**32, 1)):
            with self.subTest(previous=previous, current=current), self.assertRaises(ValueError):
                self.verify(self.key.assertion(self.challenge, self.origin, current), previous)

    def test_refuse_substitution_malformed_fields_or_wrong_signature(self):
        other = AdminKey()
        response = self.key.assertion(self.challenge, self.origin)
        foreign = other.assertion(self.challenge, self.origin)
        for field in ("id", "rawId", "type", "authenticatorAttachment", "clientExtensionResults"):
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.verify(response | {field: "platform"})
        for field in response["response"]:
            for value in (None, "malformed=", response["response"][field] + "="):
                with self.subTest(field=field), self.assertRaises(ValueError):
                    self.verify(response | {"response": response["response"] | {field: value}})
        for field in ("signature", "userHandle"):
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.verify(response | {"response": response["response"] | {field: foreign["response"][field]}})

    def test_refuse_unusable_configuration_before_the_ceremony(self):
        for origin in ("http://approve.example.test", "https://user@site.test", "https://site.test/path",
                       "https://site.test:443", "https://site.test:65536", "https://127.0.0.1", "https://site..test"):
            with self.subTest(origin=origin), self.assertRaises(ValueError):
                rp.request_options(self.credential, self.challenge, origin)
        with self.assertRaises(ValueError):
            rp.request_options(self.credential, b"", self.origin)
        for changes in ({3: -35}, {-1: 2}, {1: 3}, {-2: bytes(32), -3: bytes(32)}, {-4: b"extra"}):
            public = b64(cbor2.dumps(self.key.cose | changes, canonical=True))
            with self.assertRaises(ValueError):
                rp.request_options(self.credential | {"public_key": public}, self.challenge, self.origin)


if __name__ == "__main__":
    unittest.main()
