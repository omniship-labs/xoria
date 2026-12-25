#!/usr/bin/env python3
"""Uploads an Android App Bundle to a Google Play track (google-play.yml).

    PLAY_SERVICE_ACCOUNT_JSON='{...}' \\
      python3 tools/ci/play_upload.py <bundle.aab> <track> [release name]

Uses the Google Play Developer API (androidpublisher v3) with a service
account key: one edit, the bundle upload, the track's new release, then the
commit. Standard library only, with openssl for the RS256 signature, so no
third-party action ever sees the key.

The release goes out to the track's testers at once ("completed"). A new app
that has never been published in Play Console only takes draft releases, so
when Google says so the script starts a fresh edit and uploads the bundle
again as a draft, to roll out by hand in Play Console.

Google Play takes the very first bundle of an app only from Play Console, not
from the API, so that one is uploaded by hand (docs/store/google-play.md).
"""
import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

PACKAGE = "dev.omniship.xoria"
SCOPE = "https://www.googleapis.com/auth/androidpublisher"
TOKEN_URL = "https://oauth2.googleapis.com/token"
API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
UPLOAD_API = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications"
TRACKS = ("internal", "alpha", "beta", "production")
DRAFT_APP_ERROR = "only releases with status draft may be created on draft app"


class PlayError(Exception):
    def __init__(self, status: int, body: str):
        super().__init__(f"Google Play answered {status}: {body}")
        self.status = status
        self.body = body


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def openssl_sign(private_key_pem: str, data: bytes) -> bytes:
    """RS256: SHA-256 with RSA, by openssl, with the key in a private temp file."""
    with tempfile.NamedTemporaryFile("w", suffix=".pem", delete=False) as f:
        f.write(private_key_pem)
        key_path = f.name
    try:
        os.chmod(key_path, 0o600)
        return subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path],
                              input=data, capture_output=True, check=True).stdout
    finally:
        os.remove(key_path)


def make_jwt(account: dict, now: int, sign=openssl_sign) -> str:
    """The signed assertion Google's token endpoint swaps for an access token."""
    header = {"alg": "RS256", "typ": "JWT"}
    if account.get("private_key_id"):
        header["kid"] = account["private_key_id"]
    claims = {
        "iss": account["client_email"],
        "scope": SCOPE,
        "aud": account.get("token_uri") or TOKEN_URL,
        "iat": now,
        "exp": now + 3600,
    }
    signing_input = (b64url(json.dumps(header, separators=(",", ":")).encode()) + "." +
                     b64url(json.dumps(claims, separators=(",", ":")).encode()))
    signature = sign(account["private_key"], signing_input.encode("ascii"))
    return signing_input + "." + b64url(signature)


def load_account(raw: str) -> dict:
    try:
        account = json.loads(raw)
    except json.JSONDecodeError as e:
        raise SystemExit(f"PLAY_SERVICE_ACCOUNT_JSON is not JSON ({e.msg})") from None
    missing = [k for k in ("client_email", "private_key") if not account.get(k)]
    if missing:
        raise SystemExit("PLAY_SERVICE_ACCOUNT_JSON has no " + " or ".join(missing) +
                         ": paste the whole key file of the service account")
    return account


def track_release(version_code: int, status: str, name: str = "", notes: str = "") -> dict:
    release = {"versionCodes": [str(version_code)], "status": status}
    if name:
        release["name"] = name[:50]
    if notes:
        release["releaseNotes"] = [{"language": "en-US", "text": notes[:500]}]
    return release


def is_draft_app_error(err: Exception) -> bool:
    return isinstance(err, PlayError) and DRAFT_APP_ERROR in err.body.lower()


def is_used_version_error(err: Exception) -> bool:
    """Google Play takes each version code once. The code is the build number,
    which is the same for every build of one commit, so a second run of a
    commit (a nightly run twice, or a release of a commit a nightly sent) hits
    this, and the bundle is already on Play."""
    if not isinstance(err, PlayError):
        return False
    body = err.body.lower()
    return "version code" in body and "already been used" in body


def http(method: str, url: str, token: str = "", data: bytes = None,
         content_type: str = "application/json", timeout: int = 600) -> dict:
    req = urllib.request.Request(url, data=data, method=method)
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    if data is not None:
        req.add_header("Content-Type", content_type)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            body = resp.read()
    except urllib.error.HTTPError as e:
        raise PlayError(e.code, e.read().decode("utf-8", "replace")) from None
    return json.loads(body) if body else {}


def access_token(account: dict, request=http, now=None, sign=openssl_sign) -> str:
    assertion = make_jwt(account, int(now if now is not None else time.time()), sign)
    form = urllib.parse.urlencode({
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
        "assertion": assertion,
    }).encode()
    answer = request("POST", account.get("token_uri") or TOKEN_URL, data=form,
                     content_type="application/x-www-form-urlencoded")
    return answer["access_token"]


def publish(token: str, bundle: bytes, track: str, status: str, name: str = "",
            notes: str = "", request=http, package: str = PACKAGE) -> int:
    """One edit: upload the bundle, put it on the track, commit. Returns the version code."""
    base = f"{API}/{package}/edits"
    edit = request("POST", base, token, data=b"{}")["id"]
    uploaded = request("POST", f"{UPLOAD_API}/{package}/edits/{edit}/bundles?uploadType=media",
                       token, data=bundle, content_type="application/octet-stream")
    code = int(uploaded["versionCode"])
    body = {"track": track, "releases": [track_release(code, status, name, notes)]}
    request("PUT", f"{base}/{edit}/tracks/{track}", token, data=json.dumps(body).encode())
    request("POST", f"{base}/{edit}:commit", token, data=b"")
    return code


def upload(bundle: bytes, track: str, account: dict, name: str = "", notes: str = "",
           request=http, now=None, sign=openssl_sign) -> tuple:
    """Uploads as a completed release, or as a draft while the app is a draft.

    Returns (version code, status)."""
    if track not in TRACKS:
        raise SystemExit(f"unknown track {track!r}: one of {', '.join(TRACKS)}")
    token = access_token(account, request, now, sign)
    try:
        return publish(token, bundle, track, "completed", name, notes, request), "completed"
    except PlayError as e:
        if is_used_version_error(e):
            return None, "already"
        if not is_draft_app_error(e):
            raise
    # The abandoned edit kept nothing, so the bundle goes up again.
    return publish(token, bundle, track, "draft", name, notes, request), "draft"


def main(argv: list) -> None:
    if len(argv) not in (3, 4):
        raise SystemExit("usage: play_upload.py <bundle.aab> <track> [release name]")
    path, track = argv[1], argv[2]
    name = argv[3] if len(argv) == 4 else ""
    raw = os.environ.get("PLAY_SERVICE_ACCOUNT_JSON", "")
    if not raw.strip():
        raise SystemExit("PLAY_SERVICE_ACCOUNT_JSON is empty")
    account = load_account(raw)
    with open(path, "rb") as f:
        bundle = f.read()
    notes = os.environ.get("PLAY_RELEASE_NOTES", "")
    try:
        code, status = upload(bundle, track, account, name, notes)
    except PlayError as e:
        raise SystemExit(str(e)) from None
    if status == "already":
        print("Google Play already has this build's version code (this commit was uploaded "
              "before), so nothing new went up.")
    elif status == "draft":
        print(f"Uploaded version code {code} to the {track} track as a draft: the app is still a "
              "draft in Play Console, so roll this release out there by hand.")
    else:
        print(f"Uploaded version code {code} to the {track} track; its testers get it once "
              "Google Play has processed it.")


if __name__ == "__main__":
    main(sys.argv)
