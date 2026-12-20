# Signing the Mac download

The Mac zip on the [Releases page](https://github.com/omniship-labs/xoria/releases) is signed with a Developer ID certificate and notarized by Apple, so it opens like any other app downloaded from the web. Without it, macOS refuses the first open and people have to right-click Xoria and choose Open.

Every nightly and stable run does this (`mac-notarize.yml`, called from `nightly.yml` and `release.yml`) once the secrets below are set. Without them the job says so, does nothing, and the Releases page keeps the ad-hoc signed zip. If Apple refuses or times out, the job fails and the run still publishes the unsigned zip; the release notes say which one went out.

The Mac App Store build on TestFlight is a different, sandboxed app with its own certificate (docs/phones.md, "Mac through TestFlight"). Apple checks App Store uploads itself, so that build is never notarized.

## How it works

1. Godot exports the Mac app on Linux with an ad-hoc signature (`build-xoria.yml`).
2. A Mac runner signs nested libraries and then the app with the Developer ID Application identity, with the hardened runtime and a secure timestamp. The app keeps the entitlements the export gave it, minus the debugger entitlement notarization refuses (`tools/ci/developer_id_entitlements.py`, `tools/ci/macos_developer_id.sh sign`).
3. It sends the app to Apple's notary service with the App Store Connect API key, waits, prints Apple's log if it is refused, and staples the ticket to the app so it opens offline too (`macos_developer_id.sh notarize`).
4. It zips the app under the same file name, and `publish` puts that zip on the Releases page in place of the unsigned one.

Neither script names Xoria or a team, so another omniship-labs project with a Mac app can copy `mac-notarize.yml` (changing the zip name it looks for) and both scripts as they are.

## Secrets

The names are shared across omniship-labs projects. The organization's public repositories can all read organization secrets on GitHub's free plan; private repositories can't, so a private repository needs its own copies.

| Secret | Value | Also used by |
| --- | --- | --- |
| `APPLE_DEVELOPER_ID_CERTIFICATE` | Base64 of a `.p12` holding the Developer ID Application certificate and its private key: `base64 -i developer-id.p12 \| pbcopy` | |
| `APPLE_DEVELOPER_ID_CERTIFICATE_PASSWORD` | The `.p12` password | |
| `APPLE_TEAM_ID` | The 10-character Team ID | TestFlight |
| `APPSTORE_API_KEY_ID`, `APPSTORE_API_ISSUER_ID`, `APPSTORE_API_KEY_P8` | The App Store Connect API key (docs/phones.md). Apple's notary service takes the same key, so no Apple ID or app-specific password is needed. | TestFlight |

eyeread.in signs its Mac app with the same kind of certificate under the older names `APPLE_CERTIFICATE` and `APPLE_CERTIFICATE_PASSWORD`. `mac-notarize.yml` reads those when the new names are missing, so the two projects can move over at their own pace.

When a secret with the same name is set at more than one level, GitHub uses the most specific one: an environment's beats the repository's, and the repository's beats the organization's.

## Set up once

By the Apple Developer account holder, on a Mac:

1. Find the Developer ID Application certificate's `.p12`. If eyeread.in's `APPLE_CERTIFICATE` came from a `.p12` you still have, use that. Otherwise open Keychain Access, My Certificates, select "Developer ID Application: ..." (with its private key) and export it as a `.p12` with a password. Only if neither exists, make a new **Developer ID Application** certificate on developer.apple.com, Certificates (it asks for a certificate signing request from Keychain Access, Certificate Assistant), install it and export it the same way.
2. In GitHub, the omniship-labs organization, Settings, Secrets and variables, Actions, add `APPLE_DEVELOPER_ID_CERTIFICATE` and `APPLE_DEVELOPER_ID_CERTIFICATE_PASSWORD`, with access for the repositories that ship Mac downloads (or all public ones).
3. Optional, so every project shares one copy: add `APPLE_TEAM_ID` and the three `APPSTORE_API_*` secrets at the organization level too. Xoria's copies in its `nightly` and `release` environments keep working either way, since they win over the organization's.
4. Run the nightly by hand (Actions, Release nightly, Run workflow). The Notarize job's summary says when the zip was signed, and the release notes say it opens like any other app.

The Developer ID certificate lasts five years. When it is renewed, replace the first two secrets.
