#!/usr/bin/env python3
"""Gets the Mac App Store provisioning profile for an app from the App Store
Connect API, making one when none fits, so no profile has to be kept in a
secret (testflight.yml, job mac).

    python3 tools/ci/mac_app_store_profile.py <bundle id> <certificate serial> <out.provisionprofile>

Needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH (the .p8 file) in the
environment: the same App Store Connect API key the iPhone upload uses. The
key needs the Admin or App Manager role to make a profile.

A profile fits when it is an active MAC_APP_STORE profile for the bundle ID
that includes the distribution certificate with the given serial number (the
one CI signs with). The newest fitting profile wins. With none, it makes
"<bundle id> Mac App Store (CI)" for that bundle ID and certificate.

Plain Python and the openssl command (for the ES256 token signature), so it
works on any project and any machine; the API calls go through one function
that tests replace.
"""

import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.appstoreconnect.apple.com"
PROFILE_TYPE = "MAC_APP_STORE"


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def der_to_raw(der: bytes, size: int = 32) -> bytes:
    """An ECDSA signature from openssl (DER: SEQUENCE of two INTEGERs) as the
    r || s form a JWT uses."""
    if len(der) < 8 or der[0] != 0x30:
        raise ValueError("not a DER signature")
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    out = b""
    for _ in range(2):
        if der[i] != 0x02:
            raise ValueError("not a DER integer")
        n = der[i + 1]
        value = der[i + 2:i + 2 + n].lstrip(b"\x00")
        if len(value) > size:
            raise ValueError("integer too long")
        out += value.rjust(size, b"\x00")
        i += 2 + n
    return out


def make_token(key_id: str, issuer: str, key_path: str, now: int = None) -> str:
    now = int(time.time()) if now is None else now
    header = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}).encode())
    payload = b64url(json.dumps({"iss": issuer, "iat": now, "exp": now + 1200,
                                 "aud": "appstoreconnect-v1"}).encode())
    signing_input = f"{header}.{payload}".encode()
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path],
                         input=signing_input, capture_output=True, check=True).stdout
    return f"{header}.{payload}.{b64url(der_to_raw(der))}"


def http_call(token: str):
    """Returns call(method, path, body=None) -> parsed JSON, against the API."""
    def call(method: str, path: str, body=None):
        req = urllib.request.Request(API + path, method=method,
                                     data=None if body is None else json.dumps(body).encode(),
                                     headers={"Authorization": f"Bearer {token}",
                                              "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                return json.loads(resp.read() or b"{}")
        except urllib.error.HTTPError as err:
            detail = err.read().decode("utf-8", "replace")[:500]
            raise SystemExit(f"App Store Connect {method} {path.split('?')[0]}: HTTP {err.code} {detail}")
    return call


def normal_serial(serial: str) -> str:
    return serial.strip().upper().replace(":", "").lstrip("0")


def find_bundle_id(call, identifier: str) -> str:
    q = urllib.parse.urlencode({"filter[identifier]": identifier, "limit": 200})
    for item in call("GET", f"/v1/bundleIds?{q}").get("data", []):
        if item.get("attributes", {}).get("identifier") == identifier:
            return item["id"]
    raise SystemExit(f"No App ID {identifier} on developer.apple.com (Identifiers)")


def find_certificate(call, serial: str) -> str:
    want = normal_serial(serial)
    q = urllib.parse.urlencode({"filter[serialNumber]": serial, "limit": 200})
    for item in call("GET", f"/v1/certificates?{q}").get("data", []):
        if normal_serial(item.get("attributes", {}).get("serialNumber", "")) == want:
            return item["id"]
    raise SystemExit(f"No certificate with serial {serial} in the team (Certificates)")


def fitting_profile(call, bundle_ref: str, certificate_ref: str):
    """The newest active Mac App Store profile for the App ID that includes
    the certificate, or None."""
    profiles = call("GET", f"/v1/bundleIds/{bundle_ref}/profiles?limit=200").get("data", [])
    fits = []
    for p in profiles:
        a = p.get("attributes", {})
        if a.get("profileType") != PROFILE_TYPE or a.get("profileState") != "ACTIVE":
            continue
        certs = call("GET", f"/v1/profiles/{p['id']}/certificates?limit=200").get("data", [])
        if any(c.get("id") == certificate_ref for c in certs):
            fits.append(p)
    fits.sort(key=lambda p: p["attributes"].get("expirationDate", ""), reverse=True)
    return fits[0] if fits else None


def get_profile(call, identifier: str, serial: str):
    """Returns (profile content bytes, name, made) for the app."""
    bundle_ref = find_bundle_id(call, identifier)
    certificate_ref = find_certificate(call, serial)
    profile = fitting_profile(call, bundle_ref, certificate_ref)
    made = False
    if profile is None:
        body = {"data": {
            "type": "profiles",
            "attributes": {"name": f"{identifier} Mac App Store (CI)", "profileType": PROFILE_TYPE},
            "relationships": {
                "bundleId": {"data": {"type": "bundleIds", "id": bundle_ref}},
                "certificates": {"data": [{"type": "certificates", "id": certificate_ref}]},
            },
        }}
        profile = call("POST", "/v1/profiles", body)["data"]
        made = True
    a = profile["attributes"]
    return base64.b64decode(a["profileContent"]), a.get("name", ""), made


def main(argv: list) -> int:
    if len(argv) != 3:
        print(__doc__.strip().splitlines()[4].strip())
        return 2
    identifier, serial, out = argv
    try:
        env = {k: os.environ[k] for k in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH")}
    except KeyError as missing:
        print(f"::error::{missing.args[0]} is not set")
        return 1
    call = http_call(make_token(env["ASC_KEY_ID"], env["ASC_ISSUER_ID"], env["ASC_KEY_PATH"]))
    content, name, made = get_profile(call, identifier, serial)
    with open(out, "wb") as f:
        f.write(content)
    print(f"{'Made' if made else 'Using'} the Mac App Store profile \"{name}\" for {identifier}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
