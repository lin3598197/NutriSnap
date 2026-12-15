#!/usr/bin/env bash
set -euo pipefail

input_apk=${1:?Expected original APK path}
output_apk=${2:?Expected signed APK path}
: "${ANDROID_HOME:?Android SDK is required}"
: "${ANDROID_SIGNING_KEYSTORE:?Missing signing keystore}"
: "${ANDROID_SIGNING_PASSWORD:?Missing signing password}"

build_tools=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)
apksigner="$build_tools/apksigner"
umask 077
keystore=$(mktemp)
trap 'rm -f -- "$keystore"' EXIT
printf '%s' "$ANDROID_SIGNING_KEYSTORE" | base64 --decode > "$keystore"
unset ANDROID_SIGNING_KEYSTORE

"$apksigner" sign --ks "$keystore" --ks-type PKCS12 --ks-key-alias nutrisnap \
  --ks-pass env:ANDROID_SIGNING_PASSWORD --out "$output_apk" "$input_apk"
unset ANDROID_SIGNING_PASSWORD

expected=$(tr -d '\r\n' < scripts/android-signing.sha256)
actual=$("$apksigner" verify --print-certs "$output_apk" |
  awk -F ': ' '/certificate SHA-256 digest: / {print $NF}' | sort -u)
if [[ "$actual" != "$expected" ]]; then
  echo "Unexpected Android signing certificate. The APK will not be published."
  exit 1
fi
