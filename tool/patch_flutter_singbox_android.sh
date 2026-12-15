#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
PROJECT_ROOT="$(cd "$PROJECT_ROOT" && pwd)"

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
    raise SystemExit("Run 'flutter pub get' before patching flutter_singbox_client.")

config = json.loads(config_path.read_text(encoding="utf-8"))
packages = [
    item for item in config.get("packages", [])
    if item.get("name") == "flutter_singbox_client"
]
if len(packages) != 1:
    raise SystemExit(
        f"Expected one flutter_singbox_client package, found {len(packages)}."
    )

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

KOTLIN_FILE="$PLUGIN_DIR/android/src/main/kotlin/dev/amirzr/singbox/service/SingboxVPNService.kt"
test -s "$KOTLIN_FILE"

python3 - "$KOTLIN_FILE" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text(encoding="utf-8")

old = "            builder.addDnsServer(options.dnsServerAddress.value)"
new = """            val dnsServers = options.dnsServerAddress
            while (dnsServers.hasNext()) {
                val dnsServerAddress = dnsServers.next()
                runCatching { builder.addDnsServer(dnsServerAddress) }
            }"""

if old in source:
    source = source.replace(old, new, 1)
elif new not in source:
    raise SystemExit(
        "Unexpected SingboxVPNService DNS bridge code; refusing an unsafe patch."
    )

path.write_text(source, encoding="utf-8")
PY

MANAGER_FILE="$PLUGIN_DIR/android/src/main/kotlin/dev/amirzr/singbox/engine/SingboxManager.kt"
test -s "$MANAGER_FILE"

python3 - "$MANAGER_FILE" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
old = """    fun disconnect() {
        disconnectCommandClient()
        val vpn = SingboxVPNService.instance
        val proxy = SingboxProxyService.instance
"""
new = """    fun disconnect() {
        val vpn = SingboxVPNService.instance
        val proxy = SingboxProxyService.instance
        _serviceState.value = if (vpn != null || proxy != null) {
            SingboxConstants.STATE_STOPPING
        } else {
            SingboxConstants.STATE_STOPPED
        }
        disconnectCommandClient()
"""
if old in source:
    source = source.replace(old, new, 1)
elif new not in source:
    raise SystemExit(
        "Unexpected SingboxManager.disconnect() implementation; "
        "refusing an unsafe patch."
    )

path.write_text(source, encoding="utf-8")
PY

echo "Patched Android service state to report STOPPING immediately on disconnect."
