#!/usr/bin/env bash
set -euo pipefail
umask 077

: "${PLAY_PACKAGE_NAME:?Set the PLAY_PACKAGE_NAME repository variable}"
: "${ANDROID_UPLOAD_KEYSTORE_B64:?Configure the Android upload keystore}"
: "${ANDROID_UPLOAD_STORE_PASSWORD:?Configure the Android keystore password}"
: "${ANDROID_UPLOAD_KEY_ALIAS:?Configure the Android upload key alias}"
: "${ANDROID_UPLOAD_KEY_PASSWORD:?Configure the Android upload key password}"

if [[ ! "$PLAY_PACKAGE_NAME" =~ ^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$ || "$PLAY_PACKAGE_NAME" == com.example.* ]]; then
  echo "Set PLAY_PACKAGE_NAME to the permanent application ID registered in Play Console." >&2
  exit 1
fi

signing_dir=$(mktemp -d "$RUNNER_TEMP/android-signing.XXXXXX")
trap 'rm -rf "$signing_dir"' EXIT
export KP_ANDROID_APPLICATION_ID="$PLAY_PACKAGE_NAME"
export KP_ANDROID_KEYSTORE="$signing_dir/upload-key"
printf '%s' "$ANDROID_UPLOAD_KEYSTORE_B64" | base64 --decode > "$KP_ANDROID_KEYSTORE"
unset ANDROID_UPLOAD_KEYSTORE_B64

flutter build appbundle --release --no-pub \
  --build-name="$RELEASE_VERSION" --build-number="$RELEASE_BUILD"
if ! jarsigner -J-Duser.language=en -verify build/app/outputs/bundle/release/app-release.aab |
  grep -Fx 'jar verified.' >/dev/null; then
  echo "The exported Android App Bundle could not be verified as signed." >&2
  exit 1
fi
