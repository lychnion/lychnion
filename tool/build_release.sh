#!/usr/bin/env bash
# Builds a release APK or app bundle signed with Lychnion's Android upload
# key. The key lives only in 1Password (item lychnion-android-upload-key
# in the Lychnion vault): it is read into a temporary file for the build
# and removed afterwards, also when the build fails. If op is signed in to
# more than one account, set OP_ACCOUNT to the one with that vault.
#
#   tool/build_release.sh            # APK  → build/app/outputs/flutter-apk/
#   tool/build_release.sh appbundle  # AAB  → dist/lychnion-<version>.aab
#   tool/build_release.sh apk --dart-define=DEV_MENU=true
#
# An app bundle is checked against tool/upload_cert_sha256.txt and copied to
# dist/. For an APK, check the signature afterwards:
#   $ANDROID_HOME/build-tools/<version>/apksigner verify --print-certs <apk>
# The certificate SHA-256 must match tool/upload_cert_sha256.txt.
set -euo pipefail
cd "$(dirname "$0")/.."

target="${1:-apk}"
shift || true
built=build/app/outputs/bundle/release/app-release.aab
if [ "$target" = appbundle ]; then
  # What goes to Google Play is always the plain release build with the
  # version in pubspec.yaml, so the name in dist/ says what is inside.
  [ $# -eq 0 ] || { echo "appbundle takes no Flutter options; use apk for test builds." >&2; exit 2; }
  version="$(awk '/^version:/ {print $2; exit}' pubspec.yaml)"
  bundle="dist/lychnion-${version}.aab"
  # Never leave an older bundle under these names if the build fails.
  rm -f "$bundle" "$built"
fi

item="op://Lychnion/lychnion-android-upload-key"
work="$(mktemp -d "${TMPDIR:-/tmp}/lychnion-sign.XXXXXX")"
cleanup() {
  if [ -f "$work/upload.p12" ]; then rm -P "$work/upload.p12"; fi
  rmdir "$work" 2>/dev/null || true
}
trap cleanup EXIT

op read "$item/keystore/p12" --out-file "$work/upload.p12" --force >/dev/null
export LYCHNION_UPLOAD_KEYSTORE="$work/upload.p12"
LYCHNION_UPLOAD_PASSWORD="$(op read "$item/credential")"
export LYCHNION_UPLOAD_PASSWORD

flutter build "$target" --release "$@"

if [ "$target" = appbundle ]; then
  tool/play_upload.sh --check "$built"
  mkdir -p dist
  cp "$built" "$bundle"
  echo "Bundle: $bundle"
fi
