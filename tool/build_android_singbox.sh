#!/usr/bin/env bash
set -euo pipefail

# Rebuild the Android libbox AAR from a pinned, stable upstream sing-box tag.
# This replaces the prerelease AAR bundled by flutter_singbox_client.
readonly SINGBOX_VERSION="${SINGBOX_VERSION:-v1.14.9}"
readonly SINGBOX_COMMIT="45705f2fd5aaece9b64ee55802b5ec04e658c6a0"
readonly PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly TEMP_ROOT="$(mktemp -d)"
readonly SINGBOX_DIR="$TEMP_ROOT/sing-box"
readonly OUTPUT_DIR="$PROJECT_ROOT/build/singbox"

cleanup() {
  rm -rf "$TEMP_ROOT"
}
trap cleanup EXIT

for command_name in git go java python3; do
  command -v "$command_name" >/dev/null 2>&1 || {
    echo "Missing required command: $command_name" >&2
    exit 1
  }
done

if [[ -z "${ANDROID_HOME:-}" ]]; then
  echo "ANDROID_HOME must point to an installed Android SDK." >&2
  exit 1
fi

if [[ -z "${ANDROID_NDK_HOME:-}" ]]; then
  echo "ANDROID_NDK_HOME must point to Android NDK r28." >&2
  exit 1
fi

if [[ ! -f "$ANDROID_HOME/licenses/android-sdk-license" ]]; then
  echo "Android SDK licenses are missing. Run sdkmanager --licenses first." >&2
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
    raise SystemExit("Run 'flutter pub get' before building sing-box.")

config = json.loads(config_path.read_text(encoding="utf-8"))
packages = [item for item in config.get("packages", []) if item.get("name") == "flutter_singbox_client"]
if len(packages) != 1:
    raise SystemExit(f"Expected one flutter_singbox_client package, found {len(packages)}.")

root_uri = packages[0]["rootUri"]
parsed = urlparse(root_uri)
if parsed.scheme == "file":
    package_dir = Path(url2pathname(unquote(parsed.path))).resolve()
else:
    package_dir = (config_path.parent / unquote(root_uri)).resolve()

if not package_dir.is_dir():
    raise SystemExit(f"Flutter plugin directory does not exist: {package_dir}")

print(package_dir)
PY
)"

readonly PLUGIN_AAR="$PLUGIN_DIR/android/libs/libbox.aar"
if [[ ! -f "$PLUGIN_AAR" ]]; then
  echo "Expected upstream AAR was not found: $PLUGIN_AAR" >&2
  exit 1
fi

"$PROJECT_ROOT/tool/patch_flutter_singbox_android.sh" "$PROJECT_ROOT"

echo "Building sing-box $SINGBOX_VERSION ($SINGBOX_COMMIT) for Android."
echo "Flutter plugin: $PLUGIN_DIR"

bash "$PROJECT_ROOT/tool/patch_flutter_singbox_client.sh"

git clone --filter=blob:none --depth 1 --branch "$SINGBOX_VERSION" \
  https://github.com/SagerNet/sing-box.git "$SINGBOX_DIR"

ACTUAL_COMMIT="$(git -C "$SINGBOX_DIR" rev-parse HEAD)"
if [[ "$ACTUAL_COMMIT" != "$SINGBOX_COMMIT" ]]; then
  echo "Unexpected sing-box source commit: $ACTUAL_COMMIT" >&2
  exit 1
fi

# SumiVPN ships VLESS only. Keep the upstream libbox bridge and Android TUN
# platform services, but exclude unrelated proxy products that pull in
# Cronet/Naive, Tailscale, OpenVPN, OpenConnect, Clash API and USB/IP.
BUILD_FILE="$SINGBOX_DIR/cmd/internal/build_libbox/main.go"
python3 - "$BUILD_FILE" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
lines = path.read_text(encoding="utf-8").splitlines()
core_index = [
    index for index, line in enumerate(lines)
    if line.strip().startswith('sharedTags = append(sharedTags, "with_gvisor"')
]
tailscale_index = [
    index for index, line in enumerate(lines)
    if line.strip().startswith('sharedTags = append(sharedTags, "with_tailscale"')
]
if len(core_index) != 1 or len(tailscale_index) != 1:
    raise SystemExit("Unexpected upstream libbox build-tag layout; refusing an unsafe patch.")

lines[core_index[0]] = (
    '\tsharedTags = append(sharedTags, "with_gvisor", "with_quic", '
    '"with_utls", "badlinkname", "tfogo_checklinkname0")'
)
del lines[tailscale_index[0]]
path.write_text("\n".join(lines) + "\n", encoding="utf-8")
PY

go install github.com/sagernet/gomobile/cmd/gomobile@v0.1.12
go install github.com/sagernet/gomobile/cmd/gobind@v0.1.12
"$(go env GOPATH)/bin/gomobile" init

(
  cd "$SINGBOX_DIR"
  go run ./cmd/internal/build_libbox
)

if [[ ! -s "$SINGBOX_DIR/libbox.aar" ]]; then
  echo "The sing-box build did not produce libbox.aar." >&2
  exit 1
fi

mkdir -p "$PLUGIN_DIR/android/libs" "$OUTPUT_DIR"
cp "$SINGBOX_DIR/libbox.aar" "$PLUGIN_AAR"
cp "$SINGBOX_DIR/libbox.aar" "$OUTPUT_DIR/libbox.aar"
printf '%s\n' "$SINGBOX_VERSION" > "$OUTPUT_DIR/SINGBOX_VERSION"
printf '%s  %s\n' "$(sha256sum "$OUTPUT_DIR/libbox.aar" | cut -d' ' -f1)" "libbox.aar" > "$OUTPUT_DIR/SHA256SUMS.txt"

echo "Installed stable sing-box $SINGBOX_VERSION into $PLUGIN_AAR"
echo "SHA-256: $(cut -d' ' -f1 "$OUTPUT_DIR/SHA256SUMS.txt")"
