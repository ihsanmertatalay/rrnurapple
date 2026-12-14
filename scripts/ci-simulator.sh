#!/bin/bash
# CI için temiz bir simülatör oluşturur ve kimliğini (UDID) yazdırır.
#   scripts/ci-simulator.sh "<ad>" "<tercih edilen cihaz türleri, | ile ayrılmış>" [iOS sürüm öneki]
# Örnek: scripts/ci-simulator.sh NR-iPhone "iPhone 17 Pro Max|iPhone 16 Pro Max" 26.
set -euo pipefail

NAME="$1"
PREFERRED="$2"
RUNTIME_PREFIX="${3:-}"

RUNTIME=$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
prefix = sys.argv[1]
runtimes = [r for r in json.load(sys.stdin)["runtimes"]
            if r.get("isAvailable") and r.get("platform", "iOS") == "iOS" and r["identifier"].split(".")[-1].startswith("iOS-")
            and r["version"].startswith(prefix)]
if not runtimes:
    sys.exit("uygun iOS simülatör sürümü yok: " + prefix)
runtimes.sort(key=lambda r: [int(p) for p in r["version"].split(".") if p.isdigit()])
print(runtimes[-1]["identifier"])
' "$RUNTIME_PREFIX")

DEVICE_TYPE=$(xcrun simctl list devicetypes -j | python3 -c '
import json, sys
names = {t["name"]: t["identifier"] for t in json.load(sys.stdin)["devicetypes"]}
for preferred in sys.argv[1].split("|"):
    if preferred in names:
        print(names[preferred])
        break
else:
    sys.exit("cihaz türü bulunamadı: " + sys.argv[1])
' "$PREFERRED")

xcrun simctl delete "$NAME" >/dev/null 2>&1 || true
UDID=$(xcrun simctl create "$NAME" "$DEVICE_TYPE" "$RUNTIME")
echo "simülatör: $NAME · $DEVICE_TYPE · $RUNTIME · $UDID" >&2
echo "$UDID"
