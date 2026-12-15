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

PLATFORM_FILE="$PLUGIN_DIR/android/src/main/kotlin/dev/amirzr/singbox/platform/BoxPlatformInterface.kt"
test -s "$PLATFORM_FILE"

python3 - "$PLATFORM_FILE" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
source = source.replace("import android.os.Build\n", "")

legacy_methods = [
    "    override fun useProcFS(): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q\n",
    "    override fun systemCertificates(): StringIterator = EmptyStringIterator()\n",
]
for method in legacy_methods:
    source = source.replace(method, "")

legacy_iterator = """private class EmptyStringIterator : StringIterator {
    override fun len(): Int = 0
    override fun hasNext(): Boolean = false
    override fun next(): String = ""
}

"""
source = source.replace(legacy_iterator, "")

marker = "    override fun sendNotification(notification: Notification) {}\n}"
new_methods = """    override fun cancelNotification(identifier: String, typeID: Int) {}

    override fun checkPlatformShell() {}

    override fun createBridge(options: BridgeOptions): BridgeSession? = null

    override fun lookupSFTPServer(): String = ""

    override fun lookupUser(username: String): PlatformUser? = null

    override fun openShellSession(
        user: PlatformUser,
        command: String,
        environ: StringIterator,
        term: String,
        rows: Int,
        cols: Int,
    ): ShellSession? = null

    override fun readSystemSSHHostKey(): String = ""

    override fun tailscaleHostname(): String = ""

    override fun underAppStore(): Boolean = false

    override fun usePlatformBridge(): Boolean = false

    override fun usePlatformShell(): Boolean = false

    override fun sendNotification(notification: Notification) {}
}"""
if new_methods in source:
    pass
elif marker in source:
    source = source.replace(marker, new_methods, 1)
else:
    raise SystemExit(
        "Unexpected BoxPlatformInterface layout; refusing to patch the "
        "sing-box platform bridge."
    )

path.write_text(source, encoding="utf-8")
PY

BOX_SERVICE_FILE="$PLUGIN_DIR/android/src/main/kotlin/dev/amirzr/singbox/service/BoxService.kt"
test -s "$BOX_SERVICE_FILE"

python3 - "$BOX_SERVICE_FILE" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
marker = """    override fun writeDebugMessage(message: String?) {
        Log.d("sing-box", message ?: "")
    }
}"""
replacement = """    override fun writeDebugMessage(message: String?) {
        Log.d("sing-box", message ?: "")
    }

    override fun connectSSHAgent(): Int {
        throw UnsupportedOperationException(
            "SSH agent forwarding is not supported by this Android VPN client."
        )
    }
}"""
if replacement in source:
    pass
elif marker in source:
    source = source.replace(marker, replacement, 1)
else:
    raise SystemExit(
        "Unexpected BoxService CommandServerHandler layout; refusing an unsafe patch."
    )

path.write_text(source, encoding="utf-8")
PY

echo "Patched the Android bridge for sing-box 1.14.x: VPN state, DNS iterator, and unused platform capabilities."
