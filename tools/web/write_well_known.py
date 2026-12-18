#!/usr/bin/env python3
"""Writes the files that let invite links open the apps (issue #328).

    python3 tools/web/write_well_known.py _site

- .well-known/apple-app-site-association: iPhone and iPad open
  https://xoria.omniship.dev/?join=... in the app (universal links). Needs the
  real Apple Team ID in export_presets.cfg (application/app_store_team_id);
  the placeholder writes nothing.
- .well-known/assetlinks.json: Android opens the same links in the app (app
  links). Needs the release signing key's SHA-256 fingerprint in the
  ANDROID_CERT_SHA256 environment variable (a repository variable); none
  writes nothing.

Without these files the links open the web game, which joins by itself.
"""
import json
import os
import re
import sys

APP_ID = "dev.omniship.xoria"
PLACEHOLDER_TEAM = "XORIATEAM0"


def team_id(presets_text: str) -> str:
    m = re.search(r'^application/app_store_team_id="([A-Z0-9]{10})"', presets_text, re.M)
    if not m or m.group(1) == PLACEHOLDER_TEAM:
        return ""
    return m.group(1)


def apple_file(team: str) -> dict:
    return {"applinks": {"details": [{
        "appIDs": [f"{team}.{APP_ID}"],
        "components": [{"?": {"join": "??????"}, "comment": "Invite links for friends far away"}],
    }]}}


def android_file(fingerprint: str) -> list:
    return [{
        "relation": ["delegate_permission/common.handle_all_urls"],
        "target": {"namespace": "android_app", "package_name": APP_ID,
                   "sha256_cert_fingerprints": [fingerprint]},
    }]


def clean_fingerprint(raw: str) -> str:
    hexes = re.sub(r"[^0-9A-Fa-f]", "", raw or "").upper()
    if len(hexes) != 64:
        return ""
    return ":".join(hexes[i:i + 2] for i in range(0, 64, 2))


def main(site: str, presets_path: str = "export_presets.cfg") -> list:
    written = []
    out = os.path.join(site, ".well-known")
    with open(presets_path, encoding="utf-8") as f:
        team = team_id(f.read())
    finger = clean_fingerprint(os.environ.get("ANDROID_CERT_SHA256", ""))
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
    main(sys.argv[1] if len(sys.argv) > 1 else "_site")
