#!/usr/bin/env bash
# Puts the team's App Store certificates into a throwaway keychain that
# codesign, productbuild and xcodebuild can use without a prompt
# (.github/actions/testflight-iphone and testflight-mac). Runs on a Mac.
#
#   signing_keychain.sh setup
#       Reads CERTS_P12 (base64 of a .p12) and CERTS_PASSWORD from the
#       environment, makes the keychain, adds it to the search list and
#       writes KEYCHAIN=<path> to $GITHUB_ENV.
#   signing_keychain.sh cleanup
#       Deletes the keychain named by $KEYCHAIN, if any.
set -euo pipefail

case "${1:-}" in
  setup)
    : "${CERTS_P12:?CERTS_P12 is not set}" "${CERTS_PASSWORD:?CERTS_PASSWORD is not set}"
    tmp="${RUNNER_TEMP:-$(mktemp -d)}"
    keychain="$tmp/app-store-signing.keychain-db"
    password="$(openssl rand -hex 16)"
    echo "::add-mask::$password"
    printf '%s' "$CERTS_P12" | base64 -D > "$tmp/certs.p12"
    trap 'rm -f "$tmp/certs.p12"' EXIT
    security create-keychain -p "$password" "$keychain"
    security set-keychain-settings -lut 3600 "$keychain"
    security unlock-keychain -p "$password" "$keychain"
    security import "$tmp/certs.p12" -k "$keychain" -P "$CERTS_PASSWORD" \
      -T /usr/bin/codesign -T /usr/bin/productbuild -T /usr/bin/security
    security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" > /dev/null
    # shellcheck disable=SC2046 # the list is one path per word
    security list-keychains -d user -s "$keychain" $(security list-keychains -d user | tr -d '"')
    echo "KEYCHAIN=$keychain" >> "${GITHUB_ENV:-/dev/null}"
    echo "Signing identities:"
    security find-identity -v "$keychain" | sed -E 's/^ *[0-9]+\) [0-9A-F]+ /  /'
    ;;
  cleanup)
    if [ -n "${KEYCHAIN:-}" ]; then security delete-keychain "$KEYCHAIN" || true; fi
    ;;
  *)
    echo "usage: $0 setup | cleanup" >&2
    exit 2
    ;;
esac
