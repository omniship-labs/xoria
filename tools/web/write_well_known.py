#!/usr/bin/env python3
"""Writes the files that let invite links open the apps (issue #328).

    python3 tools/web/write_well_known.py _site

- .well-known/apple-app-site-association: iPhone and iPad open
  https://xoria.omniship.dev/?join=... in the app (universal links), and
  without the app, in its App Clip (issue #311). Needs the
  Apple Team ID: the APPLE_TEAM_ID environment variable (the CI secret the iOS
  builds use), else a real one in export_presets.cfg
  (application/app_store_team_id); the placeholder writes nothing.
- .well-known/assetlinks.json: Android opens the same links in the app (app
  links). Lists the SHA-256 fingerprints of the certificates the app is signed
  with: those in android_certs.txt beside this script (the APK on the Releases
  page, and Google Play's own keys), and any in the ANDROID_CERT_SHA256
  environment variable (a repository variable, separated by commas). None
  writes nothing.

Without these files the links open the web game, which joins by itself.
"""
import json
import os
import re
import sys

APP_ID = "dev.omniship.xoria"
CLIP_ID = APP_ID + ".Clip"
PLACEHOLDER_TEAM = "XORIATEAM0"
CERTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "android_certs.txt")


def clean_team(raw: str) -> str:
    team = (raw or "").strip().upper()
    if not re.fullmatch(r"[A-Z0-9]{10}", team) or team == PLACEHOLDER_TEAM:
        return ""
    return team


def team_id(presets_text: str, env_team: str = "") -> str:
    team = clean_team(env_team)
    if team:
        return team
    m = re.search(r'^application/app_store_team_id="([^"]*)"', presets_text, re.M)
    return clean_team(m.group(1)) if m else ""


def apple_file(team: str) -> dict:
    return {"applinks": {"details": [{
        "appIDs": [f"{team}.{APP_ID}"],
        "components": [{"?": {"join": "??????"}, "comment": "Invite links for friends far away"}],
    }]}, "appclips": {"apps": [f"{team}.{CLIP_ID}"]}}


def android_file(fingerprints) -> list:
    if isinstance(fingerprints, str):
        fingerprints = [fingerprints]
    return [{
        "relation": ["delegate_permission/common.handle_all_urls"],
        "target": {"namespace": "android_app", "package_name": APP_ID,
                   "sha256_cert_fingerprints": list(fingerprints)},
    }]


def clean_fingerprint(raw: str) -> str:
    hexes = re.sub(r"[^0-9A-Fa-f]", "", raw or "").upper()
    if len(hexes) != 64:
        return ""
    return ":".join(hexes[i:i + 2] for i in range(0, 64, 2))


def clean_fingerprints(raw: str) -> list:
    """Every valid fingerprint in a comma, semicolon or space separated list, once each."""
    found = []
    for part in re.split(r"[,;\s]+", raw or ""):
        finger = clean_fingerprint(part)
        if finger and finger not in found:
            found.append(finger)
    return found


def read_certs(path: str) -> str:
    """The fingerprints in android_certs.txt, without its comments."""
    if not path:
        return ""
    with open(path, encoding="utf-8") as f:
        return "\n".join(line.split("#", 1)[0] for line in f)


def main(site: str, presets_path: str = "export_presets.cfg", certs_path: str = "") -> list:
    written = []
    out = os.path.join(site, ".well-known")
    with open(presets_path, encoding="utf-8") as f:
        team = team_id(f.read(), os.environ.get("APPLE_TEAM_ID", ""))
    finger = clean_fingerprints(read_certs(certs_path) + "\n" + os.environ.get("ANDROID_CERT_SHA256", ""))
    if team or finger:
        os.makedirs(out, exist_ok=True)
    if team:
        path = os.path.join(out, "apple-app-site-association")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(apple_file(team), f, indent=2)
        written.append(path)
    if finger:
        path = os.path.join(out, "assetlinks.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(android_file(finger), f, indent=2)
        written.append(path)
    print("App link files:", ", ".join(written) if written else "none (no Team ID or signing key yet)")
    return written


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "_site", certs_path=CERTS)
