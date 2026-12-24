#!/usr/bin/env python3
"""Sets a TestFlight build's What to Test text through the App Store Connect API.

    testflight_notes.py --bundle-id ID --build-number N --platform IOS|MAC_OS
                        --notes-file FILE [--wait-minutes M] [--strict]

Needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH (the .p8 key file) in the
environment: the same App Store Connect API key testflight.yml uploads with.
Waits for the build to show up in App Store Connect (Apple takes a few minutes
to process an upload), then writes the text into every language the build has
What to Test in, or en-US when it has none. It only fills in What to Test: it
never submits a build for review or changes who can test it.

Uses only the standard library and the openssl command (to sign the API
token), so it runs on any GitHub runner. Unless --strict, a failure is a
warning and the exit code 0, because notes never hold back a build.
"""

from __future__ import annotations

import argparse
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
LIMIT = 4000


class ApiError(Exception):
    def __init__(self, status: int, message: str):
        super().__init__(f"HTTP {status}: {message}")
        self.status = status


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der: bytes, size: int = 32) -> bytes:
    """openssl signs ES256 as a DER sequence of r and s; a JWT wants r || s."""
    if len(der) < 8 or der[0] != 0x30:
        raise ValueError("not a DER signature")
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        if der[i] != 0x02:
            raise ValueError("not a DER integer")
        length = der[i + 1]
        value = der[i + 2:i + 2 + length].lstrip(b"\x00")
        if len(value) > size:
            raise ValueError("integer too long")
        parts.append(value.rjust(size, b"\x00"))
        i += 2 + length
    return parts[0] + parts[1]


def make_token(key_id: str, issuer_id: str, key_path: str, now: int | None = None,
               sign=None) -> str:
    now = int(time.time()) if now is None else now
    header = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}).encode())
    payload = b64url(json.dumps({"iss": issuer_id, "iat": now, "exp": now + 1200,
                                 "aud": "appstoreconnect-v1"}).encode())
    signing_input = f"{header}.{payload}".encode()
    if sign is None:
        def sign(data: bytes) -> bytes:
            return subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path],
                                  input=data, capture_output=True, check=True).stdout
    return f"{header}.{payload}.{b64url(der_to_raw(sign(signing_input)))}"


class Client:
    def __init__(self, token: str, opener=None):
        self.token = token
        self.opener = opener or urllib.request.urlopen

    def request(self, method: str, path: str, body: dict | None = None) -> dict:
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(API + path, data=data, method=method, headers={
            "Authorization": f"Bearer {self.token}", "Content-Type": "application/json"})
        try:
            with self.opener(req, timeout=60) as resp:
                text = resp.read().decode()
        except urllib.error.HTTPError as error:
            detail = error.read().decode(errors="replace")[:500]
            raise ApiError(error.code, detail) from None
        return json.loads(text) if text else {}


def find_app_id(client: Client, bundle_id: str) -> str:
    query = urllib.parse.urlencode({"filter[bundleId]": bundle_id, "fields[apps]": "bundleId"})
    apps = [a for a in client.request("GET", f"/v1/apps?{query}").get("data", [])
            if a.get("attributes", {}).get("bundleId") == bundle_id]
    if not apps:
        raise LookupError(f"no app with bundle id {bundle_id} for this API key")
    return apps[0]["id"]


def find_build(client: Client, app_id: str, build_number: str, platform: str) -> dict | None:
    query = urllib.parse.urlencode({
        "filter[app]": app_id, "filter[version]": build_number,
        "filter[preReleaseVersion.platform]": platform, "limit": "5"})
    builds = client.request("GET", f"/v1/builds?{query}").get("data", [])
    return builds[0] if builds else None


def set_what_to_test(client: Client, build_id: str, text: str) -> list[str]:
    """Writes text into each of the build's languages; returns their locales."""
    existing = client.request("GET", f"/v1/builds/{build_id}/betaBuildLocalizations").get("data", [])
    if not existing:
        client.request("POST", "/v1/betaBuildLocalizations", {"data": {
            "type": "betaBuildLocalizations",
            "attributes": {"locale": "en-US", "whatsNew": text},
            "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}})
        return ["en-US"]
    for loc in existing:
        client.request("PATCH", f"/v1/betaBuildLocalizations/{loc['id']}", {"data": {
            "type": "betaBuildLocalizations", "id": loc["id"], "attributes": {"whatsNew": text}}})
    return [loc.get("attributes", {}).get("locale", "?") for loc in existing]


def run(client: Client, bundle_id: str, build_number: str, platform: str, text: str,
        wait_seconds: int, poll: int = 30, sleep=time.sleep, clock=time.monotonic) -> str:
    text = text.strip()
    if len(text) > LIMIT:
        text = text[:LIMIT - 1].rstrip() + "…"
    app_id = find_app_id(client, bundle_id)
    deadline = clock() + wait_seconds
    while True:
        build = find_build(client, app_id, build_number, platform)
        state = build and build.get("attributes", {}).get("processingState")
        if build and state in ("INVALID", "FAILED"):
            raise RuntimeError(f"build {build_number} ({platform}) is {state} in App Store Connect")
        if build:
            try:
                locales = set_what_to_test(client, build["id"], text)
                return f"What to Test set on build {build_number} ({platform}) in {', '.join(locales)}."
            except ApiError as error:
                # A build still processing can refuse the change; try again.
                if error.status != 409 or clock() >= deadline:
                    raise
        if clock() >= deadline:
            raise TimeoutError(f"build {build_number} ({platform}) did not show up in App Store Connect in time")
        sleep(poll)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--bundle-id", required=True)
    parser.add_argument("--build-number", required=True)
    parser.add_argument("--platform", choices=["IOS", "MAC_OS"], required=True)
    parser.add_argument("--notes-file", required=True)
    parser.add_argument("--wait-minutes", type=int, default=40)
    parser.add_argument("--strict", action="store_true")
    args = parser.parse_args(argv)
    try:
        with open(args.notes_file, encoding="utf-8") as f:
            text = f.read()
        token = make_token(os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["ASC_KEY_PATH"])
        print(run(Client(token), args.bundle_id, args.build_number, args.platform, text, args.wait_minutes * 60))
        return 0
    except Exception as error:  # notes must never fail a build unless asked
        print(f"::{'error' if args.strict else 'warning'}::Could not set What to Test: {error}")
        return 1 if args.strict else 0


if __name__ == "__main__":
    sys.exit(main())
