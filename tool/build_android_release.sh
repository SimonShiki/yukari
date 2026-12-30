#!/usr/bin/env bash
set -euo pipefail

version="${1:?usage: build_android_release.sh <version> <channel> <service_module_tag>}"
channel="${2:?usage: build_android_release.sh <version> <channel> <service_module_tag>}"
service_module_tag="${3:?usage: build_android_release.sh <version> <channel> <service_module_tag>}"

umask 077
keystore="${RUNNER_TEMP:-/tmp}/yukari-release.jks"
trap 'rm -f "$keystore"' EXIT

if [ -n "${ANDROID_KEYSTORE_BASE64:-}" ]; then
  printf '%s' "$ANDROID_KEYSTORE_BASE64" | base64 -d > "$keystore"
  export ANDROID_KEYSTORE_PATH="$keystore"
elif [ -n "${ANDROID_KEYSTORE_PASSWORD:-}${ANDROID_KEY_ALIAS:-}${ANDROID_KEY_PASSWORD:-}" ]; then
  echo "error: Android signing secrets are incomplete; ANDROID_KEYSTORE_BASE64 is unset" >&2
  exit 1
elif [ "$channel" = "canary" ]; then
  echo "warning: ANDROID_KEYSTORE_BASE64 is unset; the canary APKs are signed with the debug keystore" >&2
else
  echo "error: ANDROID_KEYSTORE_BASE64 is unset; a published release cannot ship debug-signed APKs" >&2
  exit 1
fi
unset ANDROID_KEYSTORE_BASE64

# EasyTier ships only arm64-v8a and x86_64, so the APKs keep those two ABIs.
flutter build apk --release --split-per-abi --target-platform android-arm64,android-x64 \
  --dart-define="SERVICE_MODULE_RELEASE_TAG=$service_module_tag" \
  --dart-define="APP_CHANNEL=$channel"

mkdir -p build/release-apk
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk \
  "build/release-apk/yukari-$version-android-arm64-v8a.apk"
cp build/app/outputs/flutter-apk/app-x86_64-release.apk \
  "build/release-apk/yukari-$version-android-x86_64.apk"
