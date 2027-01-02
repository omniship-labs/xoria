# Putting Xoria on a phone

Phone builds come from CI. Android needs no account; iPhone builds go to TestFlight through the paid Apple Developer team, or can be built from Xcode with any Apple ID.

| Where | Android | iPhone |
| --- | --- | --- |
| A pull request or main | The `xoria-test-phones` artifact of the `build` run (signed in to GitHub, from the run's Summary page) | Same artifact |
| Nightly or stable | Google Play internal testing, or `xoria-<version>-android.apk` on the [Releases page](https://github.com/omniship-labs/xoria/releases) | TestFlight, or `xoria-<version>-ios-xcode.zip` on the same page |

## Android

1. Open the APK on the phone (download it there, or copy it over).
2. When Android asks, allow installs from that app (your browser or Files).
3. Tap Install.

The game's own Android code (`addons/xoria_native/android`: the share sheet, and invite links that open the app) is compiled by Godot's Gradle build, which both Android presets use. To export one by hand, install the build template first (Project, Install Android Build Template).

Until a release key is added as the `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS` secrets, every build is signed with its own throwaway key. Android then refuses to install a new build over an old one: uninstall Xoria first.

## Android through Google Play

Every nightly and stable build also makes an Android App Bundle and uploads it to Google Play's internal testing track (`google-play.yml`), once the release key and the `PLAY_SERVICE_ACCOUNT_JSON` secret are set. Testers on the Play Console list get it from the Play Store, which updates it by itself. Setting up the account, the key and the first upload: [store/google-play.md](store/google-play.md).

Google Play signs the apps it installs with its own app signing key, so a phone moving between the Play Store build and an APK from the Releases page has to uninstall Xoria first.

## iPhone through TestFlight

Every nightly and stable build is signed and uploaded to App Store Connect (`testflight.yml`), once the secrets below are set. Install Apple's TestFlight app on the iPhone; new builds show there about half an hour after the nightly, and TestFlight can update them by itself. Testers in the App Store Connect team get builds straight away; testers outside it need Apple's beta review first.

GitHub sometimes has no free Mac machine and cancels an upload after about 15 minutes. `nightly-retry.yml` then runs the jobs that missed out again, waiting 5 minutes first and twice as long each time, up to seven attempts in all (about seven hours), unless a newer nightly has started.

Set up once, by the Apple Developer account holder:

1. In [App Store Connect](https://appstoreconnect.apple.com), Apps, add a new iOS app with the bundle ID `dev.omniship.xoria` (register the ID under Certificates, Identifiers & Profiles first if it is not offered) and SKU `xoria`.
2. Users and Access, Integrations, App Store Connect API: make a Team key with the Admin role (signing needs it to make the distribution certificate), download the `.p8` file and note the Key ID and the Issuer ID.
3. Find the 10-character Team ID under Membership details on developer.apple.com.
4. In the GitHub repository, Settings, Environments, open `nightly` (and `release`) and add these secrets:

| Secret | Value |
| --- | --- |
| `APPLE_TEAM_ID` | The Team ID |
| `APPSTORE_API_KEY_ID` | The Key ID |
| `APPSTORE_API_ISSUER_ID` | The Issuer ID |
| `APPSTORE_API_KEY_P8` | The whole text of the `.p8` file |

5. Run the nightly by hand (Actions, Release nightly, Run workflow) to try it.

The iPhone app is built on GitHub's `xcode-27` machine with the newest finished Xcode there, 27.1 or later (`tools/ci/ios_xcode.sh`). That matters twice: only an app built with the iOS 27.1 SDK fills both screens of an iPhone Duo (an older build sits in a phone-sized box when the phone is opened), and App Store Connect stops taking builds made with an SDK older than iOS 27 in April 2027. Building by hand needs Xcode 27.1 or later for the same reason.

Half open, an iPhone Duo reports the strip at its hinge to the game (`XoriaFoldWatch` in `addons/xoria_native/ios/XoriaNative.swift`, the `fold` message), and `XoriaLayoutFit.fold_layout()` lays the game out round it. To see it on a computer, start the game with `-- --fold=<x>,<y>,<w>,<h>,half` in screen pixels.

Once the team's `APPLE_APP_STORE_CERTIFICATE` secrets are set (see "Mac through TestFlight"), the iPhone build signs with that Apple Distribution certificate and an App Store profile that fastlane fetches or makes. Without them Xcode's automatic signing makes a new Apple Development certificate on every run, because the runner forgets its key each time, and Apple stops signing once the team holds too many. Old certificates made that way ("Created via API" under Certificates) can be revoked; nothing uses them after the run that made them.

Every build of main shows the same version, such as `1.0.1 (600364)`: the website, the phones, the Mac app and the desktop downloads. The first part is the patch after the latest stable tag (1.0.1 after `v1.0.0`), or `TEST_VERSION` in `.github/actions/latest-stable-version` when that is higher, because the App Store takes no more builds of a version it has approved. Raise `TEST_VERSION` to test a bigger step, such as 1.1.0. The number in brackets is 600000 plus the commits on main (`tools/ci/build_number.mjs`), so it goes up by one with each merge, and the same number means the same code. The App Store takes each number once: the same commit sent again reads `600333.1`.

## Mac through TestFlight

The same nightly and stable runs also send the Mac app to TestFlight (`testflight.yml`, on the same Mac machine), once the iPhone secrets above and the two below are set. Testers install Apple's TestFlight app on their Mac (macOS 13 or later on Apple silicon, 11 or later on Intel) and see Xoria there beside the iPhone build.

The Mac build is the same app sandboxed for the Mac App Store (the "macOS App Store" export preset): it may make outgoing connections (online play, through the relay), use Bluetooth (friends close by) and write to the Pictures folder (photo mode). Godot exports it on Linux with an ad-hoc signature; a Mac runner signs it for the store, wraps it in an installer package and uploads it. Godot names the Pictures access `com.apple.security.files.pictures.*`, which App Store Connect refuses, so the signing step swaps it for Apple's `com.apple.security.assets.pictures.*` (and the same for Music and Movies). Without the secrets the job only checks the unsigned app (`tools/ci/check_mac_app.py`).

The two secrets belong to the Apple team, not to Xoria, so they can be organization secrets that every app of the team uses. The app's own Mac App Store provisioning profile needs no secret: fastlane (already on GitHub's Mac runners) fetches it with the App Store Connect API key, and makes one on the first run when none fits. The profile carries the App ID's capabilities, so it includes Game Center (on for the App ID already, for the iPhone build); the signing step stops if it doesn't. The scripts take the bundle ID and app name from the job's `env`, so another Godot app can use the same job.

Set up once, by the Apple Developer account holder:

1. In App Store Connect, the Xoria app lists the macOS platform beside iOS (seen there on 20 Dec). It keeps the bundle ID `dev.omniship.xoria`, so one purchase covers iPhone, iPad and Mac (universal purchase).
2. On developer.apple.com, Certificates, make a **Mac Installer Distribution** certificate, and an **Apple Distribution** certificate if there isn't one whose private key is on your Mac (the one Xcode's automatic signing uses for the iPhone builds lives in Apple's cloud and can't be exported). Each asks for a certificate signing request: Keychain Access, Certificate Assistant, Request a Certificate From a Certificate Authority, saved to disk. Download both certificates and double-click them to add them to the keychain.
3. In Keychain Access, under My Certificates, select both ("Apple Distribution: ..." and "3rd Party Mac Developer Installer: ...") and export them together as one `.p12` file with a password.
4. In GitHub, add these as organization secrets (Organization settings, Secrets and variables, Actions) with access for this repository, or in the repository's `nightly` and `release` environments:

| Secret | Value |
| --- | --- |
| `APPLE_APP_STORE_CERTIFICATE` | The `.p12` as base64: `base64 -i certs.p12 \| pbcopy` |
| `APPLE_APP_STORE_CERTIFICATE_PASSWORD` | The `.p12` password |

5. Run the nightly by hand to try it. The Mac build carries the same version and build number as the iPhone build of the same run.

The certificates run out after a year: make new ones, export them the same way and replace both secrets. The profile follows by itself, since the job makes a new one for the new certificate.

The App Store build takes no incoming connections (App Review turned down 1.0.0 for asking to, 28 Dec 2026), so it has no play over Wi-Fi: friends close by find it over Bluetooth, and anyone else plays through the relay, by invite link or 6-letter code. The Mac download from the Releases page also finds friends on the same Wi-Fi. Game Center works on the Mac too (see Game Center below). How the Mac build plays is only known once someone has installed it from TestFlight.

## iPhone from Xcode

Without TestFlight, the build is an Xcode project you build and run on a Mac. A free Apple ID is enough, but such an install stops opening after 7 days; with a paid Apple Developer team it lasts a year.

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

With an `APPLE_TEAM_ID` secret (the 10-character ID Xcode shows for the team), CI writes the team into the project, so step 2 is only needed when that team is not yours.

A Personal Team can't sign the Associated Domains capability, which lets invite links open the app. With one, remove Associated Domains under Signing & Capabilities before pressing Run: invite links then open the web game instead.

## iPad windows

The iPad app can share the screen and live in a window of any size, down to 375 by 600 points. Godot's Xcode template marks every app as full screen only (`UIRequiresFullScreen`), so the export step takes that out (`addons/xoria_native/xcode_project.gd`), and CI fails when it is there or an orientation is missing.

From iPadOS 26 a window has its buttons in the top left corner, over the app, and the safe area leaves them out. `XoriaWindowRoom` in `ios/XoriaNative.swift` adds their height to the safe area, so the game's own top buttons move below them.

To check on an iPad: open the app, turn on windowed apps in Settings, then make the window small, tall, wide and full screen again. The players' cards and Back should stay clear of the window's buttons, and nothing should be cut off.

## App icon (iPhone, iPad and Mac)

The app icon on iPhone, iPad and the Mac is a layered Liquid Glass icon (`addons/xoria_native/ios/Icon/AppIcon.icon`, written by `art/brand/make_logo.py`). `tools/ios/add_targets.rb` adds it to the Xcode project for the app and the App Clip, and `tools/ci/mac_icon.sh` compiles it into both Mac apps before they are signed. An unsigned Mac build, and macOS before 26, show the flat icon.

## Widgets (iPhone and iPad)

Widgets are an app extension (`addons/xoria_native/ios/XoriaWidgets`, SwiftUI and WidgetKit, iOS 17 and later; the game itself still runs on iOS 15). Godot can't make an extension, so right after the iPhone export CI runs `tools/ios/add_targets.rb`, which copies the folder into the Xcode project, adds the `XoriaWidgets` target with the bundle ID `dev.omniship.xoria.widgets`, and embeds it in the app. The extension takes the app's team, version and build number. The game and its widgets share the App Group `group.dev.omniship.xoria`, where the game leaves what the widgets show.

For TestFlight the extension needs its own App Store profile: `testflight.yml` fetches one for `dev.omniship.xoria.widgets` next to the app's, and `tools/ios/set_profiles.rb` gives each target its own.

Set up once, by the Apple Developer account holder, on developer.apple.com under Certificates, Identifiers & Profiles:

1. Identifiers, the + button, App Groups: register `group.dev.omniship.xoria`.
2. Identifiers, App IDs, `dev.omniship.xoria`: tick App Groups, Configure, pick `group.dev.omniship.xoria`, Save. Apple marks the app's profiles invalid; the next TestFlight run makes a new one.
3. Identifiers, the + button, App IDs, App: register `dev.omniship.xoria.widgets` (description "Xoria widgets"), tick App Groups and pick the same group.

Until then the nightly's TestFlight upload fails at signing. Building from Xcode with a Personal Team: if Xcode can't sign the App Groups capability, remove it under Signing & Capabilities from both the Xoria and XoriaWidgets targets (or delete the XoriaWidgets target); the game works without widgets.

## Invite links on phones

An invite link opens the installed app, on iPhone, iPad and Android; without the app it opens the web game. Android decides when the app is installed, by checking `https://xoria.omniship.dev/.well-known/assetlinks.json` against the app's signature:

- A build signed with a throwaway key (pull requests) never passes that check. To try links with one: Settings, Apps, Xoria, Open by default, Add link, tick `xoria.omniship.dev`.
- A phone that had Xoria before that file was on the site may need the app installed again, or a day or so, until Android checks again.
- `adb shell pm get-app-links dev.omniship.xoria` says `verified` once it has passed.

On a computer the link opens the web page, which offers **Open** beside the download for someone who has the app. The app has to have been started once, so the computer knows about it. On Windows the entry is `HKEY_CURRENT_USER\Software\Classes\xoria`, on Linux `~/.local/share/applications/dev.omniship.xoria.links.desktop`; deleting it undoes it.

## What CI checks

- The Android APK (with Gradle, so the native Android code is compiled) and the Xcode project are exported on Linux for every pull request, and the Play bundle when something the Android build depends on changed. `tools/ci/check_android_native.sh` checks that the native code is in both.
- When a pull request changes the iPhone build, a macOS runner compiles the Xcode project for iPhone, unsigned, with the widget extension added. Main doesn't repeat it: every nightly compiles the project for TestFlight.
- How it feels on a real phone is only known once someone has played it there.

## Finding out why an online game got stuck

1. Tap the screen with three fingers, or press F3 (fn and F3 on a Mac). The frame meter shows, with a **Connection log** button under it. This works on any screen, in the apps and on the web.
2. Press **Connection log**. The top says where each code and game stands now; under it are the last 300 things online play did, newest first.
3. Press **Share** (it copies the text where there is no share sheet) and send it on. It holds no names or whole codes. The friend's log from the same time helps most.

## The first launch, and closing the app during it

After an install, or an update that changes shaders, the phone prepares every look in the world before the title shows. iOS gives an app 5 s to close, and only the main thread hears it ask. So the launch never does that work in one go:

- The launch screen stays up while the engine's background threads prepare what they can, and then the world is drawn a few new looks a frame, unseen (`game/shader_prep.gd`).
- The night sparkles, whose shaders the main thread has to wait for, are set moving one a frame (`stir_next` in `game/world/world.gd`).
- Once iOS asks, the app is gone within 2 s, whatever is still being prepared (`XoriaQuickExit` in `XoriaNative.swift`).

An app closed too slowly leaves a crash log with `0x8BADF00D` and "Failed to terminate gracefully after 5.0s". Match its addresses with that build's symbols (the `xoria-ios-dsyms-<build>` artifact of the run that made it).

The iOS preset's `shader_baker/enabled` has no effect yet: Godot bakes only from an editor that draws with the phone's renderer and can make Metal shaders, which takes a Mac, and CI exports on Linux with `--headless`.

## Finding what slows a phone down

1. Start a game on this device and tap the screen with three fingers. The frame meter shows at the top left, with a **Performance check** button under it (F3 on a keyboard).
2. Play for a while, best to the end of a game. While the meter shows, every frame is watched for pauses.
3. Press **Performance check** and leave the phone alone for about six minutes. It draws flat out for a few seconds to bring the phone up to speed, then times each of the nine lands twice, there and back, and keeps the faster time. It flies from land to land and places a mark on each, and keeps the longest frame of both (**Flying**, **Placing**: far above the land's own time means a stutter). Then, over every land and over the whole board, it takes one part of the picture away at a time (shadows, plants, villagers and animals, mist, the lands' baked shade and so on) and times the frames with and without it. All of that is by day. Then it turns the world to night, lamps lit, times every land again (**Night**, drawn as large as by day so the two compare) and takes the slowest apart, its night lights included. The light then goes back to how it was. Stopped early, it shows the views it finished.
4. Press **Share** to send the whole report as text through the phone's share sheet; where there is none it is copied. Nothing leaves the device otherwise. **Done** starts the watching afresh.

Each part's cost is in milliseconds a frame; a phone has 33 for 30 frames a second. A cost with a + is at least that much: without the part, the frames ran into the screen's own limit. **Tested at ×1.5** means the picture was drawn 1.5 times larger each way so the costs would show, so compare the parts with each other, not with **Frame as played**.

The report ends with the play before the test: how long frames took while the game was flying, a mark was landing and so on, and the longest pauses with what had just happened, when, how long the frame took and how much of that was the game's own code (**Code**); the rest is the graphics. A star means the graphics driver made a new shader then. A pause is a frame of 50 ms or more that took at least half as long again as the frames before it.

A phone that is warm, low on battery or in Low Power Mode can draw more slowly. **Nothing drawn**, at the top of the report, is how long a frame takes with an empty picture: when it is well above the screen's own (17 ms at 60 Hz), the device or the browser is holding everything back, and frames as long as that are its doing, not the game's. Also, two runs of the same build have differed by more than half. Before comparing builds, let the phone cool down, charge it above half and turn Low Power Mode off.

The test can't run in a game with a friend on another device. The code is in `game/ui/performance_check.gd` and `game/ui/pause_log.gd`.

### How many frames a second

The phone apps find the rate they can hold (`game/pace.gd`). They start at 60 and step up or down through the rates the screen divides into: 30, 40, 60 and 120 on a 120 Hz screen, 30 and 60 on a 60 Hz one. A rate that comes out short is left at once and tried again later. The world and the menus each have their own. **Settings > Battery saver** holds everything to 30.

An iPhone allows only 60 Hz in Low Power Mode, and draws more slowly too. A performance check that says **at 60 Hz** on an iPhone Pro was made in that mode, or with the frame rate limited in the iPhone's Accessibility settings.

### Keeping the tools up with the game

These tools are part of the game, in every build. A change that adds something to the picture or to play keeps them telling the truth:

- Something new that online play sends or does adds a line to the connection log (`net/net_log.gd`).
- Something new that draws or runs all the time goes into one of the performance check's parts (`_parts` in `performance_check.gd`), or gets its own.
- Something new that happens in play tells the pause log, with `note()` (`_setup_pause_log` in `main.gd`).
- A performance fix says in its pull request what the tools showed before and after, or that they still have to be run on a phone.

## Nearby play on phones

- Android: the app asks for network access and Wi-Fi multicast (so it hears friends' beacons); none of these show a prompt.
- iPhone: the first time the app looks for friends, iOS asks to find devices on the local network, with the line "Xoria looks for friends close by, so you can play together." Saying no leaves the game code (Have a code?) and Bluetooth.
- iPhone and iPad find friends on the same Wi-Fi by Bonjour (`_xoria._udp`, in `NSBonjourServices` in the iOS preset), and Android phones and computers find them the same way. That needs no permission from Apple. Both devices need Play online open.
- Some networks keep devices apart (guest Wi-Fi in hotels and cafés, often): then only the game code works, or Bluetooth.
- To see whether an iPhone shows up, on a Mac on the same Wi-Fi: `dns-sd -B _xoria._udp`.
- On Android 17, apps that target it (API 37) have to ask before they use the local network. Xoria targets Android 16 (API 36), so nothing is asked; raising the target means adding that question.
- Bluetooth on Android: the first time the Play online screen opens, Android 12 and later ask to "find, connect to, and determine the relative position of nearby devices", Android's own words for Bluetooth. Xoria tells Android it never uses this for the player's location. Saying no leaves Wi-Fi, the code and online play. Android 11 and earlier aren't asked and have no Bluetooth play, because there it would take the location permission.
- Bluetooth on iPhone and iPad: the first time the Play online screen opens, iOS asks to use Bluetooth, with the line "Xoria finds friends close by over Bluetooth, so you can play together without Wi-Fi." Saying no leaves Wi-Fi, the code and online play. Both phones need the screen open (iOS only lets an app in front use Bluetooth this way).
- Bluetooth on Windows and Linux: `xoria-bluetooth`, in the same zip, does it, so keep it beside the game. Nothing is asked. The computer's Bluetooth has to be on, and the other device needs Play online open. Pairing the two in the system settings isn't needed.
- Bluetooth on the Mac (the App Store app and the signed download): the first time the Play online screen opens, macOS asks to use Bluetooth, with the iPhone's line. Saying no leaves Wi-Fi, the code and online play; it can be changed in System Settings, Privacy & Security, Bluetooth.
- Invite links open the app (universal links) once the site serves `/.well-known/apple-app-site-association`, which the Pages deploy writes from the `APPLE_TEAM_ID` secret; Apple's servers can take a few hours to pick it up after the first deploy. Without the app, or before then, links open the web game.

## Game Center (iPhone, iPad and Mac)

The iPhone build and the Mac App Store build carry the GameCenterKit add-on (MIT), fetched by CI from its GitHub release v1.0.1 and checked against a pinned SHA-256 (`tools/ci/fetch_game_center.sh`). The iPhone export preset turns on the Game Center entitlement; for the Mac, `tools/ci/macos_app_store.sh` adds it when it signs the app. The game signs the player in quietly at launch; Apple shows its own sheet only if nobody is signed in on the device. The player's Game Center name is filled in on What should friends call you?, where they can change it before anyone sees it.

The Mac shares the iPhone's achievements, leaderboards and challenges: they belong to the app, not to one platform. In App Store Connect, open the macOS version of Xoria and tick Game Center there too (the iPhone version has its own box). On the Mac the add-on has no leaderboard or achievements panel; the Game Center badge on the Achievements screen opens Apple's dashboard, as on the iPhone. The other desktop builds (the plain Mac download, Windows, Linux) have no Game Center.

Before this does anything on a device, in App Store Connect enable Game Center for the app `dev.omniship.xoria` and create each leaderboard and achievement the game uses (their ids are case sensitive). The signing profile must include the Game Center capability. Test with a sandbox account on a real iPhone.

### What Game Center gets (and what to create in App Store Connect)

The game copies the player's own achievements and scores to Game Center once signed in (`net/game_center_reports.gd`). An unlock is announced once: Apple's banner for a signed-in player, with the game's sound but not its toast; the toast when signed out, or when Game Center answers that the report failed (`game/achievement_announcer.gd`). Create these in App Store Connect with exactly these ids.

Achievements, prefix `dev.omniship.xoria.ach.`: `first_win`, `win_online`, `every_land`, `beat_beginner`, `beat_casual`, `beat_strong`, `beat_expert`, `beat_mirrow`, `clean_sweep`, `all_lands`, `no_land`, `ten_friends`, `full_tie`, `tie_expert`, `humble_pie` (hidden), and the ones from walking in Explore: `first_steps`, `wanderer`, `top_of_world`, `old_pine`, `every_tree`, `swim_lands`, `round_rim`. Titles and texts are in `core/achievements.gd`.

Leaderboards, prefix `dev.omniship.xoria.lb.` (win rates are sent as parts per thousand, so a rate of 50% is 500): `online_wins`, `online_win_rate`, `wins_expert`, `win_rate_beginner`, `win_rate_casual`, `win_rate_strong`, `win_rate_expert`, `win_rate_mirrow`, and `fewest_moves_beginner`, `_casual`, `_strong`, `_expert`, `_mirrow` (lowest first). The weekly boards `online_wins.weekly` and `wins_expert.weekly` get the wins counted this week: the game keeps that count on the device and restarts it every Monday 08:00 UTC, the start date and 7-day repeat set on the boards in App Store Connect (21 Dec 2026, 00:00 GMT-8). Change both together if the boards' schedule ever changes (`WEEK_START` in `core/achievements.gd`).

Challenges (Game Center, up to 20 per app, each tied to a leaderboard and approved by Apple): one per `fewest_moves_*` board is set up. The Achievements screen shows Apple's Game Center badge, which opens the dashboard with achievements, leaderboards and challenges.

## Google Play Games (Android, from Google Play)

The Google Play bundle carries the Google Play Games Services plugin (MIT), whose Android library CI fetches from its GitHub release v3.4.0 and checks against a pinned SHA-256 (`tools/ci/fetch_play_games.sh`). Our own export step (`addons/xoria_native/play_games_export.gd`) puts it in, with the game's id in the manifest, and `tools/ci/check_play_games.sh` checks that the finished bundle has both. The APK on the Releases page has no Google code in it, so it has no Google Play Games.

Google's library signs in the player's Play Games profile by itself when the game opens; the game never opens a sign-in sheet. Until the player has a name in the game, it also asks Google for their Play Games name and fills it in on What should friends call you?, where they can change it before anyone sees it. Once signed in, the game copies the player's achievements and scores across (`net/play_games_reports.gd`), including what was earned before. Google shows its own banner beside the game's. A button on the Achievements screen, there only for a signed-in player, opens Google's list of the leaderboards.

In Play Console, Grow users, Play Games Services, Setup and management:

- **Configuration:** the game project, linked to the "OmniShip Labs" Google Cloud project. Its id is `GAME_ID` in `net/play_games_ids.gd`. It needs an Android credential for each app signing certificate Google Play signs Xoria with (Protected with Play, Play Store protection, Manage Play app signing): copies from the store carry Google's certificate, not the upload key's. A copy signed with any other certificate runs, but never signs in.
- **Achievements:** all of `core/achievements.gd`, imported from the zip that `tools/play/make_achievements_zip.py` makes (names, texts, points, goals and medals). An import only adds, so for a new achievement name just its id, import that zip, and copy the id Google gives it into `net/play_games_ids.gd`; a test fails until it is there. Once published, an achievement can be edited or archived, not deleted, and its goal type and hidden state are fixed.
- **Leaderboards:** the same 15 as in Game Center, in the table below, with the pictures in `art/game_center/leaderboards/` at 512 x 512. Google makes up each one's id, which goes in `LEADERBOARDS` in `net/play_games_ids.gd`; a test fails until it is there. Once published, a board can't be deleted and its order is fixed.
- **Testers:** until the game project is published, only the Google accounts listed here can sign in. Saved drafts work for them.

| Leaderboard | Name in Play Console | Shown as | Order |
| --- | --- | --- | --- |
| `online_wins` | Online wins | Whole number | Larger is better |
| `online_wins.weekly` | Online wins in a week | Whole number | Larger is better |
| `online_win_rate` | Online win rate | One decimal place, in % | Larger is better |
| `wins_expert` | Wins against Thunderhead | Whole number | Larger is better |
| `wins_expert.weekly` | Wins against Thunderhead in a week | Whole number | Larger is better |
| `win_rate_beginner`, `_casual`, `_strong`, `_expert`, `_mirrow` | Win rate against Wisp, Mist, Nimbus, Thunderhead, Mirrow | One decimal place, in % | Larger is better |
| `fewest_moves_beginner`, `_casual`, `_strong`, `_expert`, `_mirrow` | Fewest moves to beat Wisp, Mist, Nimbus, Thunderhead, Mirrow | Whole number | Smaller is better |

Google's boards differ from Game Center's in two ways. Google always keeps a player's best score, so a win rate board shows the best rate they have had. And every Google board has daily, weekly and all-time views, with weeks that start on Sunday at 00:00 in UTC-7, so on Android the game counts its weekly wins by that week (`GOOGLE_WEEK_START` in `core/achievements.gd`). On the two weekly boards, "this week" is the week's ranking and "all time" is the best week anyone has had.

To test on a phone: be on that list, install Xoria from the internal testing link, have a Play Games profile (the Google Play Games app makes one), then open Xoria. A "Welcome back" banner from Google means it signed in. Reset an achievement on its page in Play Console to earn it again.
