#!/usr/bin/env bash
# Upload the app bundle to Google Play internal testing (docs/release-builds.md).
#
#   tool/play_upload.sh --notes-ja "…" [--notes-en "…"] [--publish] [bundle.aab]
#   tool/play_upload.sh --publish-draft
#   tool/play_upload.sh --check [bundle.aab]
#
# Without --publish the release is saved as a draft that testers don't see.
# Publish it later with --publish-draft or in Play Console; the same bundle
# can't be uploaded twice, because its version code is used. With --publish
# it goes out to internal testers at once and removes a draft waiting there.
# --publish-draft only takes the draft with the version in pubspec.yaml.
# --check only looks at the bundle:
# no sign-in, no network. The bundle defaults to dist/lychnion-<version>.aab
# from tool/build_release.sh appbundle.
#
# No key file: the script asks Google for a short-lived token of the service
# account in LYCHNION_PLAY_SERVICE_ACCOUNT through your own gcloud sign-in.
# To use a gcloud configuration other than your default one, set
# CLOUDSDK_ACTIVE_CONFIG_NAME (gcloud reads it).
set -euo pipefail

package="com.lychnion.app"
track=internal
api="https://androidpublisher.googleapis.com/androidpublisher/v3/applications/$package"
upload_api="https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/$package"

usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' >&2; exit "${1:-2}"; }
fail() { echo "$*" >&2; exit 1; }

mode=upload publish=false upload_args=false notes_ja="" notes_en="" aab=""
set_mode() {
  [ "$mode" = upload ] || { echo "Use only one of --check and --publish-draft." >&2; usage; }
  mode="$1"
}
while [ $# -gt 0 ]; do
  case "$1" in
    --publish) publish=true upload_args=true ;;
    --publish-draft) set_mode publish-draft ;;
    --check) set_mode check ;;
    --notes-ja) [ $# -ge 2 ] && [ "${2:0:2}" != -- ] || usage; notes_ja="$2" upload_args=true; shift ;;
    --notes-en) [ $# -ge 2 ] && [ "${2:0:2}" != -- ] || usage; notes_en="$2" upload_args=true; shift ;;
    -h|--help) usage 0 ;;
    -*) echo "Unknown option: $1" >&2; usage ;;
    "") echo "The bundle path is empty." >&2; usage ;;
    *) [ -z "$aab" ] || { echo "Only one bundle path." >&2; usage; }; aab="$1" ;;
  esac
  shift
done

# Any upload argument, even an empty one, means an upload was meant.
if [ "$mode" = publish-draft ] && { $upload_args || [ -n "$aab" ]; }; then
  echo "--publish-draft takes nothing else: it publishes the draft already in Play." >&2
  usage
fi
if [ "$mode" = check ] && $upload_args; then
  echo "--check takes only a bundle path." >&2
  usage
fi

# A relative bundle path is relative to where the script was started.
case "$aab" in ""|/*) ;; *) aab="$PWD/$aab" ;; esac
cd "$(dirname "$0")/.."

need() { command -v "$1" >/dev/null || fail "$1 is needed on PATH."; }

version="$(awk '/^version:/ {print $2; exit}' pubspec.yaml)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+$ ]] ||
  fail "pubspec.yaml needs a version like 1.2.3+N (N is the version code), not \"$version\"."
if [ "$mode" != publish-draft ]; then
  need keytool
  aab="${aab:-dist/lychnion-${version}.aab}"
  [ -f "$aab" ] || fail "No bundle at $aab; run tool/build_release.sh appbundle first."

  upload_sha256="$(cat tool/upload_cert_sha256.txt)"
  cert="$(keytool -printcert -jarfile "$aab" 2>&1)" || fail "keytool could not read $aab: $cert"
  signer="$(awk '/SHA256:/ {print $2; exit}' <<<"$cert")"
  [ -n "$upload_sha256" ] && [ "$signer" = "$upload_sha256" ] ||
    fail "$aab is not signed with Lychnion's upload key (signer SHA-256: ${signer:-none})."
fi
if [ "$mode" = check ]; then
  echo "$aab is signed with the upload key. Nothing was uploaded."
  exit 0
fi

need gcloud; need curl; need jq
if [ "$mode" = upload ]; then
  [ -n "$notes_ja" ] || fail "Release notes in Japanese are required (--notes-ja)."
  for notes in "$notes_ja" "$notes_en"; do
    # jq counts characters, also when the shell's locale is not UTF-8.
    [ "$(jq -rn --arg s "$notes" '$s | length')" -le 500 ] ||
      fail "Release notes are limited to 500 characters."
  done
fi
service_account="${LYCHNION_PLAY_SERVICE_ACCOUNT:-}"
[ -n "$service_account" ] ||
  fail "Set LYCHNION_PLAY_SERVICE_ACCOUNT to the upload service account's email (docs/release-builds.md)."

call() { # method url [curl args…]; prints the response, fails with Google's message
  # The token goes to curl through a file descriptor, not the command line (ps).
  local method="$1" url="$2" out status curl_exit=0
  shift 2
  out="$(curl -sS -X "$method" -H @<(printf 'Authorization: Bearer %s\n' "$token") \
    -w '\n%{http_code}' "$@" "$url")" || curl_exit=$?
  status="${out##*$'\n'}"
  out="${out%$'\n'*}"
  # A cut-off answer can still say 200, so curl's own result counts too.
  if [ "$curl_exit" != 0 ] || [ "${status:0:1}" != 2 ]; then
    echo "Google API: $method $url → HTTP ${status:-none}, curl exit $curl_exit" >&2
    jq -r '.error.message // .' <<<"$out" >&2 2>/dev/null || echo "$out" >&2
    return 1
  fi
  printf '%s' "$out"
}
json=(-H "Content-Type: application/json")

# A short-lived token of the service account, issued for your gcloud account.
token="$(gcloud auth print-access-token)" || fail "gcloud is not signed in (gcloud auth login)."
token="$(call POST \
  "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/${service_account}:generateAccessToken" \
  "${json[@]}" -d '{"scope":["https://www.googleapis.com/auth/androidpublisher"],"lifetime":"3600s"}' \
  | jq -r '.accessToken // empty')" || token=""
[ -n "$token" ] ||
  fail "Could not get a token for the service account (your account needs Service Account Token Creator on it)."

edit="$(call POST "$api/edits" "${json[@]}" -d '{}' | jq -r '.id // empty')"
[ -n "$edit" ] || fail "Google Play did not open an edit."
# Drop the edit if anything below fails, so no half-done change is left open.
trap 'call DELETE "$api/edits/$edit" >/dev/null 2>&1 || true' EXIT

current="$(call GET "$api/edits/$edit/tracks/$track")"
jq -e 'type == "object"' <<<"$current" >/dev/null || fail "Unexpected answer for the $track track."
live="$(jq '[.releases[]? | select(.status != "draft") | .versionCodes[]? | tonumber] | max // 0' <<<"$current")"
[ "${version##*+}" -gt "$live" ] ||
  fail "Testers already have version code $live; pubspec.yaml says ${version##*+}. Raise +BUILD and build again."

finish() { # track JSON: save it and commit the edit
  jq -e '.releases | length > 0' <<<"$1" >/dev/null || fail "No release to save; nothing was changed."
  call PUT "$api/edits/$edit/tracks/$track" "${json[@]}" -d "$1" >/dev/null
  # Without this option a commit cancels a Google review that is under way.
  call POST "$api/edits/$edit:commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW" \
    -H "Content-Length: 0" >/dev/null ||
    fail "The commit failed. Look at the $track track in Play Console before trying again."
  trap - EXIT
}

if [ "$mode" = publish-draft ]; then
  draft="$(jq -c '[.releases[]? | select(.status == "draft")]' <<<"$current")"
  case "$(jq length <<<"$draft")" in
    1) ;;
    0) fail "There is no draft on $track testing to publish." ;;
    *) fail "There is more than one draft on $track testing; publish the right one in Play Console." ;;
  esac
  name="$(jq -r '.[0].name // "without a name"' <<<"$draft")"
  codes="$(jq -r '(.[0].versionCodes // []) | join(", ")' <<<"$draft")"
  [ "$codes" = "${version##*+}" ] ||
    fail "The draft $name has version code $codes, pubspec.yaml says ${version##*+}; publish it in Play Console if you mean it."
  # The draft replaces the release testers have now. Name, bundle and notes
  # stay as they were saved.
  release="$(jq -n --arg track "$track" --argjson draft "$draft" \
    '{track: $track, releases: [$draft[0] | .status = "completed"]}')"
  finish "$release"
  echo "Published the draft $name (version code $codes) to $track testing."
  exit 0
fi

echo "Uploading $aab ($version) to $package …"
version_code="$(call POST "$upload_api/edits/$edit/bundles?uploadType=media" \
  -H "Content-Type: application/octet-stream" --data-binary "@$aab" | jq -r .versionCode)"
[ "$version_code" = "${version##*+}" ] ||
  fail "Play reads version code $version_code, pubspec.yaml says ${version##*+}."

status=draft
if $publish; then status=completed; fi
# A draft goes next to the release testers have now, which has to be sent
# along to stay on the track; an older draft is replaced.
release="$(jq -n --arg track "$track" --arg code "$version_code" --arg name "$version" \
  --arg status "$status" --arg ja "$notes_ja" --arg en "$notes_en" --argjson current "$current" '
  {track: $track, releases: (
    (if $status == "draft" then [$current.releases[]? | select(.status != "draft")] else [] end) + [{
      name: $name, versionCodes: [$code], status: $status,
      releaseNotes: ([{language: "ja-JP", text: $ja}]
        + (if $en == "" then [] else [{language: "en-US", text: $en}] end))
    }])}')"
finish "$release"

if $publish; then
  echo "Published $version to $track testing."
else
  echo "Saved $version as a draft on $track testing; testers don't see it yet."
  echo "Publish it with tool/play_upload.sh --publish-draft, or in Play Console."
fi
