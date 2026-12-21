"""Verify one admin assertion against an independently approved registration.

The broker owns the origin, selected credential, operation-bound random challenge,
expiry, one-use transaction and persistent counter. UV alone cannot identify a
hardware model or PIN modality. Qualify those separately at enrollment.
"""

import base64
import json
import re
from urllib.parse import urlsplit

import cbor2
from webauthn import generate_authentication_options, options_to_json, verify_authentication_response
from webauthn.helpers import decode_credential_public_key, decoded_public_key_to_cryptography
from webauthn.helpers.exceptions import WebAuthnException
from webauthn.helpers.structs import CredentialDeviceType, PublicKeyCredentialDescriptor, UserVerificationRequirement


def _require(ok):
    if not ok:
        raise ValueError("Administrator WebAuthn policy failed")


def _encode(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _decode(value, limit):
    _require(isinstance(value, str) and 0 < len(value) <= (limit * 4 + 2) // 3)
    data = base64.b64decode(value + "=" * (-len(value) % 4), altchars=b"-_", validate=True)
    _require(data and _encode(data) == value)
    return data


def validate_credential(credential):
    """Require a discoverable credential handle and canonical ES256 public COSE key."""
    _require(isinstance(credential, dict))
    _decode(credential.get("id"), 1023)
    _decode(credential.get("user_handle"), 64)
    public = _decode(credential.get("public_key"), 77)
    _require(len(public) == 77 and public[0] == 0xA5)
    try:
        key = decode_credential_public_key(public)
        # EC2, ES256 and P-256. Exclude extra fields, private material and ambiguous encodings.
        _require(isinstance(key.x, bytes) and isinstance(key.y, bytes) and len(key.x) == len(key.y) == 32)
        _require(public == cbor2.dumps({1: 2, 3: -7, -1: 1, -2: key.x, -3: key.y}, canonical=True))
        decoded_public_key_to_cryptography(key)
    except (WebAuthnException, AttributeError, KeyError, TypeError, OverflowError) as error:
        raise ValueError("Invalid administrator key") from error


def _rp_id(credential, challenge, origin):
    validate_credential(credential)
    _require(isinstance(challenge, bytes) and 32 <= len(challenge) <= 64)
    _require(isinstance(origin, str) and re.fullmatch(r"https://[a-z0-9.-]+(:[1-9][0-9]{0,4})?", origin))
    parts = urlsplit(origin)
    host = parts.hostname
    _require(host and len(host) <= 253 and parts.port != 443 and "." in host)
    _require(all(re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", label)
                 for label in host.split(".")) and host.split(".")[-1].isalpha())
    return host


def request_options(credential, challenge, origin):
    """Return JSON-compatible PublicKeyCredentialRequestOptions for the approved key only."""
    options = generate_authentication_options(
        rp_id=_rp_id(credential, challenge, origin), challenge=challenge,
        allow_credentials=[PublicKeyCredentialDescriptor(id=_decode(credential["id"], 1023))],
        user_verification=UserVerificationRequirement.REQUIRED,
    )
    return json.loads(options_to_json(options))


def _unique(items):
    fields = dict(items)
    _require(len(fields) == len(items))
    return fields


def verify_assertion(credential, response, challenge, origin, previous_count):
    """Return the new sign count after verification. Never accept a counterless key."""
    rp_id = _rp_id(credential, challenge, origin)
    _require(type(previous_count) is int and 0 <= previous_count < 2**32)
    _require(isinstance(response, dict) and response.get("id") == response.get("rawId") == credential["id"])
    _require(response.get("type") == "public-key" and response.get("authenticatorAttachment") in (None, "cross-platform"))
    _require(response.get("clientExtensionResults", {}) == {})
    assertion = response.get("response")
    _require(isinstance(assertion, dict) and assertion.get("userHandle") == credential["user_handle"])
    _decode(assertion.get("signature"), 80)
    # No extensions or attested credential data were requested during authentication.
    _require(len(_decode(assertion.get("authenticatorData"), 37)) == 37)
    client = _decode(assertion.get("clientDataJSON"), 4096)
    try:
        fields = json.loads(client.decode("utf-8"), object_pairs_hook=_unique)
        _require(isinstance(fields, dict) and fields.get("crossOrigin", False) is False and "topOrigin" not in fields)
        _require(fields.get("challenge") == _encode(challenge))
        result = verify_authentication_response(
            credential=response, expected_challenge=challenge, expected_rp_id=rp_id, expected_origin=origin,
            credential_public_key=_decode(credential["public_key"], 77), credential_current_sign_count=previous_count,
            require_user_verification=True,
        )
    except (WebAuthnException, TypeError, RecursionError) as error:
        raise ValueError("Administrator assertion refused") from error
    _require(result.credential_device_type == CredentialDeviceType.SINGLE_DEVICE and not result.credential_backed_up)
    _require(result.new_sign_count > previous_count)
    return result.new_sign_count
