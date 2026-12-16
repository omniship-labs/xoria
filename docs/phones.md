# Putting Xoria on a phone

Phone builds come from CI. No paid Apple or Google account is needed to try them.

| Where | Android | iPhone |
| --- | --- | --- |
| A pull request or main | The `xoria-test-phones` artifact of the `build` run (signed in to GitHub, from the run's Summary page) | Same artifact |
| Nightly or stable | `xoria-<version>-android.apk` on the [Releases page](https://github.com/omniship-labs/xoria/releases) | `xoria-<version>-ios-xcode.zip` on the same page |

## Android

1. Open the APK on the phone (download it there, or copy it over).
2. When Android asks, allow installs from that app (your browser or Files).
3. Tap Install.

Until a release key is added as the `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS` secrets, every build is signed with its own throwaway key. Android then refuses to install a new build over an old one: uninstall Xoria first.

## iPhone

Apple only lets an app onto an iPhone through Xcode or the App Store, so the build is an Xcode project you build on a Mac. A free Apple ID is enough. Such an install stops opening after 7 days; build it again to renew it.

Once:

1. Install Xcode from the Mac App Store and open it once.
2. In Xcode, Settings, Accounts, add your Apple ID.
3. On the iPhone, turn on Settings, Privacy & Security, Developer Mode, and restart when asked.

Each build:

1. Unzip `xoria-<version>-ios-xcode.zip` (or the zip inside the artifact) and open `Xoria.xcodeproj`.
2. Click the Xoria project, then the Xoria target, then Signing & Capabilities. Pick your team, shown as your name with "(Personal Team)". If Xcode says the bundle identifier is taken, add something of your own to the end of it, such as `dev.omniship.xoria.mj`.
3. Plug in the iPhone, unlock it, and pick it at the top of the Xcode window.
4. Press Run. The first build takes a few minutes.
5. The first time, the iPhone won't open an app from a new developer: go to Settings, General, VPN & Device Management, tap your Apple ID and trust it, then open Xoria.

With an `IOS_TEAM_ID` secret (the 10-character ID Xcode shows for the team), CI writes the team into the project, so step 2 is only needed when that team is not yours.

## What CI checks

- The Android APK and the Xcode project are exported on Linux for every pull request.
- A macOS runner compiles the Xcode project for the iOS simulator, unsigned.
- How it feels on a real phone is only known once someone has played it there.
