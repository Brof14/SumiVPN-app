#!/usr/bin/env bash
set -euo pipefail

readonly PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly CONFIG_PATH="$PROJECT_ROOT/.dart_tool/package_config.json"

if [[ ! -s "$CONFIG_PATH" ]]; then
  echo "Missing $CONFIG_PATH. Run 'flutter pub get' first." >&2
  exit 1
fi

PLUGIN_DIR="$(python3 - "$CONFIG_PATH" <<'PY'
import json
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse
from urllib.request import url2pathname

config_path = Path(sys.argv[1]).resolve()
config = json.loads(config_path.read_text(encoding="utf-8"))
packages = [
    item for item in config.get("packages", [])
    if item.get("name") == "flutter_singbox_client"
]
if len(packages) != 1:
    raise SystemExit(
        f"Expected one flutter_singbox_client package, found {len(packages)}."
    )

uri = urlparse(packages[0]["rootUri"])
if uri.scheme == "file":
    root = Path(url2pathname(unquote(uri.path))).resolve()
else:
    root = (config_path.parent / unquote(packages[0]["rootUri"])).resolve()
if not root.is_dir():
    raise SystemExit(f"Plugin directory does not exist: {root}")
print(root)
PY
)"

readonly SOURCE="$PLUGIN_DIR/android/src/main/kotlin/dev/amirzr/singbox/service/SingboxVPNService.kt"
if [[ ! -f "$SOURCE" ]]; then
  echo "Unsupported flutter_singbox_client source layout: $SOURCE" >&2
  exit 1
fi

python3 - "$SOURCE" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
content = path.read_text(encoding="utf-8")
old = "            builder.addDnsServer(options.dnsServerAddress.value)"
new = """            val dnsServers = options.dnsServerAddress
            while (dnsServers.hasNext()) {
                builder.addDnsServer(dnsServers.next())
            }"""

if new in content:
    print("sing-box DNS iterator compatibility patch already applied.")
elif content.count(old) == 1:
    path.write_text(content.replace(old, new, 1), encoding="utf-8")
    print("Applied sing-box 1.14.x DNS iterator compatibility patch.")
else:
    raise SystemExit(
        "Unsupported sing-box DNS bridge API. Refusing to edit "
        f"{path}; expected exactly one known legacy expression."
    )
PY
