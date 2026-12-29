#!/usr/bin/env bash
# Publishes release-assets/ Android split APKs, SHA256SUMS.txt, and README.md
# to the remote Zdir5 update mirror (default https://soft.xiaoz.org) under
# ${ZDIR_UPDATE_PATH}/${VERSION} using standard single-request upload.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="${1:-${VERSION:-}}"
VERSION="${VERSION#v}"
if [ -z "$VERSION" ]; then
  echo "Usage: scripts/publish-update.sh <version> (or set VERSION env)" >&2
  exit 1
fi

base_url="${ZDIR_API_URL:-https://soft.xiaoz.org}"
base_url="${base_url%/}"

if [ -z "${ZDIR_API_TOKEN:-}" ] || [ -z "${ZDIR_STORAGE_ID:-}" ] || [ -z "${ZDIR_UPDATE_PATH:-}" ]; then
  echo "Missing required configuration: ZDIR_API_TOKEN / ZDIR_STORAGE_ID / ZDIR_UPDATE_PATH" >&2
  exit 1
fi

case "$ZDIR_STORAGE_ID" in
  *[!0-9]* | '')
    echo "ZDIR_STORAGE_ID must be a numeric storage ID" >&2
    exit 1
    ;;
esac

update_path="${ZDIR_UPDATE_PATH#/}"
update_path="${update_path%/}"
if [ -z "$update_path" ]; then
  echo "ZDIR_UPDATE_PATH cannot be empty" >&2
  exit 1
fi

case "/$update_path/" in
  */../* | */./*)
    echo "ZDIR_UPDATE_PATH must not contain . or .. path segments" >&2
    exit 1
    ;;
esac

TMP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

version_dir="${update_path}/${VERSION}"
encoded_dir="$(node -e 'process.stdout.write(encodeURIComponent(process.argv[1]))' "$version_dir")"

# Standard upload requires the target directory to exist; treat HTTP 409 as already created.
mkdir_body="$(node -e 'process.stdout.write(JSON.stringify({ path: process.argv[1] }))' "$version_dir")"
mkdir_resp="${TMP_DIR}/mkdir.json"
status="$(curl -sS -o "$mkdir_resp" -w '%{http_code}' \
  -X POST "${base_url}/api/v1/storages/${ZDIR_STORAGE_ID}/directories" \
  -H "Authorization: Bearer ${ZDIR_API_TOKEN}" \
  -H "Content-Type: application/json" \
  --data "${mkdir_body}")"
if [ "$status" != "200" ] && [ "$status" != "409" ]; then
  echo "Failed to create remote version directory: HTTP ${status}" >&2
  cat "$mkdir_resp" >&2
  exit 1
fi

upload_resp="${TMP_DIR}/upload.json"
files=(
  "release-assets/zdir5-mobile-v${VERSION}-android-arm64-v8a.apk"
  "release-assets/zdir5-mobile-v${VERSION}-android-armeabi-v7a.apk"
  "release-assets/SHA256SUMS.txt"
)
if [ -s release-assets/README.md ]; then
  files+=("release-assets/README.md")
else
  echo "Skipping release-assets/README.md (not present or empty)"
fi

for file in "${files[@]}"
do
  [ -f "$file" ] || { echo "Missing file to upload: ${file}" >&2; exit 1; }
  curl --fail-with-body -sS -X POST \
    "${base_url}/api/v1/storages/${ZDIR_STORAGE_ID}/upload?path=${encoded_dir}&overwrite=true" \
    -H "Authorization: Bearer ${ZDIR_API_TOKEN}" \
    -F "file=@${file}" \
    -o "$upload_resp"
  node -e '
    const fs = require("node:fs");
    const body = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    if (!body || body.code !== 200) {
      console.error(JSON.stringify(body));
      process.exit(1);
    }
  ' "$upload_resp"
  echo "Uploaded ${file}"
done
