# Install banner

A small banner on xoria.omniship.dev (the game at `/` and the info page at
`/about/`) that suggests the app for the visitor's device. One banner per
visit, closed for good on that device by its cross.

- `banner.js` picks the device from what the browser reports and shows the
  matching offer. Its pure functions are tested by `tests/web/`.
- `links.json` is the one list of where each button goes, and of the support
  email. Swap a link here and nothing else changes.
- `byline.js` is the `<omniship-byline>` footer signature every page uses.
- `frame.js` is the `<xoria-header>` and `<xoria-footer>` those pages share.
- `fill.js` puts that list into the info page, privacy page and testing guides.

## links.json

| Key | Meaning |
| --- | --- |
| `appId` | The phone apps' ID (Android package and iOS bundle), `dev.omniship.xoria`. |
| `appStoreId` | The number Apple gives the App Store listing. Set it once the listing is live: the deploy adds Safari's own app banner to both pages, and our banner steps aside in Safari (other iPhone browsers get ours, pointing at the App Store). |
| `testFlight` | A public TestFlight invite link. While `appStoreId` is empty, iPhone and iPad get "Join" with this link. |
| `playStore` | `true` once the Google Play listing is live: Android then gets the Play Store page for `appId`. |
| `playGroup` | The Google Group a tester joins first. The Android testing guide links to it. |
| `playTest` | The Google Play page where a group member becomes a tester. The Android testing guide links to it. |
| `playGuide` | The page that explains how to join the Google Play test. While `playStore` is `false`, the banner sends Android there with "Join". The banner offers Android no file; the APK is under Advanced on that page. |
| `microsoftStoreId` | The Microsoft Store product ID. Set it once that listing is live: Windows then gets the store. |
| `macAppStore` | The Mac App Store link, once there is one. |
| `support` | The support email address shown on the pages. |
| `releases` | The GitHub Releases page, for "other devices". |
| `downloads` | Left empty here. The Pages deploy fills each one with the newest file for that device from GitHub Releases (`tools/web/install_links.mjs`). |

Chrome's own install prompt for a Play Store app needs the site to be an
installable web app (a web app manifest naming the Play listing), which the
game page isn't today, so Android keeps our banner pointing at the Play Store.
Safari on a Mac has no app banner of its own, so Mac keeps ours too.

A device with nothing to offer (an empty store and no download) gets no
banner.

Decision (17 Dec 2026): one small banner that can be closed, no technical
words; phones show it just above the play buttons, computers in the top right
corner; devices whose app is not ready see nothing.
