#!/usr/bin/env bash
set -euo pipefail
umask 077

if compgen -G "assets/venue/preview-*.webp" >/dev/null; then
  echo "This checkout contains local-only venue preview maps. Move them out of assets/venue before a store build." >&2
  exit 1
fi

: "${IOS_TEAM_ID:?Set the IOS_TEAM_ID repository variable}"
: "${IOS_BUNDLE_ID:?Set the IOS_BUNDLE_ID repository variable}"
: "${IOS_DISTRIBUTION_P12_B64:?Configure the iOS distribution certificate and private key}"
: "${IOS_DISTRIBUTION_P12_PASSWORD:?Configure the iOS distribution certificate password}"
: "${IOS_APP_STORE_PROFILE_B64:?Configure the App Store provisioning profile}"

: "${KP_API_URL:?Set the production MyKP API URL}"

case "${IOS_USES_NON_EXEMPT_ENCRYPTION:-}" in
  true|false) ;;
  *) echo "Set IOS_USES_NON_EXEMPT_ENCRYPTION to true or false for App Store export compliance." >&2; exit 1 ;;
esac

signing_dir=$(mktemp -d "$RUNNER_TEMP/ios-signing.XXXXXX")
keychain="$signing_dir/release.keychain-db"
installed_profile=""
cleanup() {
  security delete-keychain "$keychain" >/dev/null 2>&1 || true
  if [[ -n "$installed_profile" ]]; then
    rm -f "$installed_profile"
  fi
  rm -rf "$signing_dir"
}
trap cleanup EXIT

printf '%s' "$IOS_DISTRIBUTION_P12_B64" | base64 -D > "$signing_dir/distribution.p12"
printf '%s' "$IOS_APP_STORE_PROFILE_B64" | base64 -D > "$signing_dir/app.mobileprovision"
unset IOS_DISTRIBUTION_P12_B64 IOS_APP_STORE_PROFILE_B64
security cms -D -i "$signing_dir/app.mobileprovision" -o "$signing_dir/profile.plist"
python3 tool/release/ios_profile.py "$signing_dir"

keychain_password=$(openssl rand -hex 24)
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import "$signing_dir/distribution.p12" -k "$keychain" \
  -P "$IOS_DISTRIBUTION_P12_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
unset IOS_DISTRIBUTION_P12_PASSWORD
security set-key-partition-list -S apple-tool:,apple: -s -k "$keychain_password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"

profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profiles"
installed_profile="$profiles/$(cat "$signing_dir/uuid").mobileprovision"
cp "$signing_dir/app.mobileprovision" "$installed_profile"
export IOS_PROFILE_NAME
IOS_PROFILE_NAME=$(cat "$signing_dir/profile-name")
fastlane ios configure_signing
plutil -replace ITSAppUsesNonExemptEncryption -bool "$IOS_USES_NON_EXEMPT_ENCRYPTION" \
  ios/Runner/Info.plist
flutter build ipa --release --no-pub \
  --dart-define="KP_API_URL=$KP_API_URL" \
  --dart-define="KP_TODAY_NEWS_URL=${KP_TODAY_NEWS_URL:-}" \
  --dart-define="KP_BOOK_MANIFEST_URL=${KP_BOOK_MANIFEST_URL:-}" \
  --dart-define="KP_BOOK_CATALOG_URL=${KP_BOOK_CATALOG_URL:-}" \
  --build-name="$RELEASE_VERSION" --build-number="$RELEASE_BUILD" \
  --export-options-plist="$signing_dir/ExportOptions.plist"

ipas=(build/ios/ipa/*.ipa)
if [[ "${#ipas[@]}" -ne 1 || ! -f "${ipas[0]}" ]]; then
  echo "Expected one exported IPA under build/ios/ipa." >&2
  exit 1
fi
mkdir -p build/store
cp "${ipas[0]}" build/store/app.ipa
