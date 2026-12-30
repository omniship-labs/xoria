# Google Play listing and setup

How Xoria gets to Google Play, and the text on its Play Store page, kept here so the repository and Play Console say the same thing. Change the text here first, then copy it into Play Console. The story follows the [story bible](../design/03-story-bible.md); the App Store side is in [app-store.md](app-store.md).

## What CI does

- Nightly and stable builds export an Android App Bundle (`.aab`) from the "Android Play" preset, Godot's Gradle build, into the artifact `xoria-<channel>-play`. It never goes on the Releases page: phones can't install a bundle. Pull requests build it only when something the Android build depends on changed.
- `google-play.yml` uploads that bundle to the **internal testing** track, once the secrets below are set. The internal track reaches only the testers listed in Play Console, with no review wait.
- Only a bundle signed with the release key goes up. Google Play remembers the key of the first bundle as the app's upload key, so a bundle signed with CI's throwaway key would tie the app to a key nobody has.
- While the app has never been published, Google only takes draft releases: the upload then lands as a draft on the internal track, to roll out in Play Console. Once a first internal release has been rolled out, each upload goes straight to testers.
- The version code is the build number (`tools/ci/build_number.mjs`, which goes up by one with each merge to main), so each new commit's upload is newer than the last. Google Play takes each version code once: a second upload of the same commit (a nightly run twice) is skipped with a notice. The app targets Android 16 (API 36), which Google Play requires of new apps and updates.

## Set up once

Done by the Play developer account holder. Each step that creates an account, accepts terms or costs money is theirs to do.

1. **Developer account.** Sign up at [Play Console](https://play.google.com/console) (a one-time US$25 fee and an identity check). A personal account made after November 2023 must run a closed test with at least 12 testers, opted in for 14 days in a row, before it can publish to production; internal testing has no such wait. An organization account needs a D-U-N-S number instead and skips that rule.
2. **Upload key.** On a Mac, make the key that signs every Android build (store it in a password manager as well, since a lost upload key means asking Google to reset it):

   ```sh
   keytool -genkeypair -v -keystore xoria-upload.keystore -alias xoria \
     -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Xoria, O=omniship-labs"
   base64 -i xoria-upload.keystore | pbcopy
   ```

   Add `ANDROID_KEYSTORE_BASE64` (the copied text), `ANDROID_KEYSTORE_PASSWORD` (the keystore password; the key password must be the same) and `ANDROID_KEY_ALIAS` (`xoria`) as organization secrets for omniship-labs (`gh secret set NAME --org omniship-labs --visibility all`), which is how they are set up today. Nightly and stable builds pass secrets to the build and sign Android with it; pull request builds pass none, so they keep a throwaway key. To keep it to the builds that ship, set them in the repository's `nightly` and `release` environments instead (create `release` first if no stable release has run yet). The APK on the Releases page is signed with it too, so a new build installs over the old one.
3. **Create the app** in Play Console: name Xoria, default language English (United States), Game, Free. Keep Play App Signing on with a Google-generated app signing key (the default).
4. **First bundle by hand.** Run the nightly (Actions, Release nightly, Run workflow), download its `xoria-nightly-play` artifact, and upload the `.aab` in Testing, Internal testing, Create new release. This fixes the package name `dev.omniship.xoria` for good. Add testers (an email list) and roll the release out.
5. **Service account for CI.** In Google Cloud Console, make a project (or use one), enable the Google Play Android Developer API, create a service account and download a JSON key for it. In Play Console, Users and permissions, invite the service account's email with access to Xoria and the "Release to testing tracks" permission. Add the whole JSON file as the secret `PLAY_SERVICE_ACCOUNT_JSON`, as an organization secret like the key or in the `nightly` and `release` environments.
6. **Invite links on Android.** `tools/web/android_certs.txt` lists the SHA-256 fingerprints of the upload key and of Google Play's app signing keys (Play Console, Protected with Play, Manage Play app signing), so links open the app whether it came from Google Play or the Releases page. When Google Play shows a new key there, add its line and keep the old ones; the next Pages deploy publishes it (`tools/web/write_well_known.py`).

## App content in Play Console

Answer these from what the game does today. If the game starts sending something new off the device, update the privacy page and these answers before that version ships.

| Section | Answer |
| --- | --- |
| Privacy policy | https://xoria.omniship.dev/about/privacy/ |
| Ads | No ads |
| App access | All of it works without signing in |
| Target audience | The account holder's choice. Including children under 13 brings in Google's Families policy and its extra rules |
| Content rating | IARC questionnaire: a strategy board game with no violence, no gambling, no purchases. Players can share the name they chose with a friend in online play |
| Data safety | Online play sends the chosen name and the moves through the relay (a Cloudflare Worker), which holds them for a friend who is away and uses the IP address to limit new codes. Nearby play stays on the local network and Bluetooth: the Bluetooth permissions are declared `neverForLocation`, and nothing found over it is sent anywhere, so it is not data collected. The version with Google Play Games also sends, for players signed in there, their Play Games profile, achievement progress and leaderboard scores to Google, and Google's library sends its own usage and diagnostic data ([Google's list](https://developer.android.com/games/pgs/data-collection)). Xoria itself has no accounts, analytics or tracking. Data is encrypted in transit (HTTPS and WSS) |
| Government apps, news, health | Not applicable |

## Store listing (English, United States)

| Field | Value |
| --- | --- |
| App name (30 characters at most) | Xoria: Ultimate Tic Tac Toe |
| Category | Game, Board |
| Tags | Strategy, Board, Puzzle |
| Contact email | The account holder's support address |
| Website | https://xoria.omniship.dev/about/ |

**Short description** (80 characters at most)

> Tic-tac-toe, but every square is a world. Outthink a friend or the computer.

**Full description** (4,000 characters at most): the App Store description in [app-store.md](app-store.md), unchanged, so both stores tell the same story.

**Graphics**

The files are in [`images/google-play/`](images/google-play/).

| Asset | Size | File |
| --- | --- | --- |
| App icon | 512 x 512 PNG | `icon.png`, the logo from `assets/ui/logo/` on a full square |
| Feature graphic | 1024 x 500 PNG or JPEG, no text near the edges | `feature-graphic.png` |
| Phone screenshots | 2 to 8, 16:9 or 9:16 | `phone/`, five captioned views rendered from the game at 1440 x 2560 |
| Tablet screenshots | 4 to 8 each for 7-inch and 10-inch, 16:9 or 9:16, sides 1080 to 7680 px | `tablet/`, the same five views sideways at 2560 x 1440, used for both sizes |
| Foldable screenshots | 3 to 8, up to 8 MB each: at least one 1:1 and one 4:3 (unfolded) and one 10:16 (outer screen). Google requires them for new games and listing changes from April 2027 | `foldable/`, in the order of the file names: five 1:1 at 2160 x 2160, two 4:3 at 2676 x 2007, one 10:16 at 1440 x 2304 |

## Later

- Production release: after the 12-tester closed test for a personal account, apply for production from the Play Console dashboard.

## Writing rules for store text

The same as the App Store's: tell the story and the game, not small features.
