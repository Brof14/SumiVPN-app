#!/usr/bin/env bash
set -euo pipefail

readonly PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly ARTIFACT_DIR="${1:?Usage: install_stable_singbox_aar.sh <artifact-directory>}"
readonly SOURCE_AAR="$ARTIFACT_DIR/libbox.aar"
readonly CHECKSUM_FILE="$ARTIFACT_DIR/SHA256SUMS.txt"

test -s "$SOURCE_AAR" || {
  echo "Stable sing-box AAR is missing: $SOURCE_AAR" >&2
  exit 1
}
test -s "$CHECKSUM_FILE" || {
  echo "Stable sing-box checksum file is missing: $CHECKSUM_FILE" >&2
  exit 1
}

EXPECTED_SHA="$(awk '$2 == "libbox.aar" { print $1 }' "$CHECKSUM_FILE")"
ACTUAL_SHA="$(sha256sum "$SOURCE_AAR" | cut -d' ' -f1)"
if [[ -z "$EXPECTED_SHA" || "$EXPECTED_SHA" != "$ACTUAL_SHA" ]]; then
  echo "Stable sing-box AAR checksum mismatch." >&2
  echo "Expected: $EXPECTED_SHA" >&2
  echo "Actual:   $ACTUAL_SHA" >&2
  exit 1
fi

PLUGIN_DIR="$(
  python3 - "$PROJECT_ROOT" <<'PY'
import json
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse
from urllib.request import url2pathname

project = Path(sys.argv[1]).resolve()
config_path = project / ".dart_tool" / "package_config.json"
if not config_path.is_file():
    raise SystemExit("Missing .dart_tool/package_config.json. Run 'flutter pub get' first.")

config = json.loads(config_path.read_text(encoding="utf-8"))
packages = [
    item for item in config.get("packages", [])
    if item.get("name") == "flutter_singbox_client"
]
if len(packages) != 1:
    raise SystemExit(
        f"Expected exactly one flutter_singbox_client package, found {len(packages)}."
    )

uri = urlparse(packages[0]["rootUri"])
if uri.scheme == "file":
    plugin_dir = Path(url2pathname(unquote(uri.path))).resolve()
else:
    plugin_dir = (config_path.parent / unquote(packages[0]["rootUri"])).resolve()

if not plugin_dir.is_dir():
    raise SystemExit(f"Resolved plugin directory does not exist: {plugin_dir}")
print(plugin_dir)
PY
)"

readonly PLUGIN_AAR="$PLUGIN_DIR/android/libs/libbox.aar"
if [[ ! -f "$PLUGIN_AAR" ]]; then
  echo "The pinned plugin AAR is missing: $PLUGIN_AAR" >&2
  exit 1
fi

cp "$SOURCE_AAR" "$PLUGIN_AAR"
INSTALLED_SHA="$(sha256sum "$PLUGIN_AAR" | cut -d' ' -f1)"
test "$INSTALLED_SHA" = "$EXPECTED_SHA"

echo "Installed stable sing-box AAR into the exact Pub-resolved plugin:"
echo "$PLUGIN_AAR"
echo "SHA-256: $INSTALLED_SHA"
