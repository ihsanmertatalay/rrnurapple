#!/bin/bash
# Uygulamayı simülatörde sabit içerikle açar ve boştaki işlemci kullanımını günlüğe yazar
# (sürekli animasyonların pil tüketimine kaba bir bakış; sonuç derlemeyi başarısız kılmaz).
#   scripts/ci-cpu.sh <UDID>
set -uo pipefail

UDID="$1"
BUNDLE=com.nurradyo.radyo
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
PID=$(xcrun simctl launch "$UDID" "$BUNDLE" -uiFixtures | awk '{print $NF}')
if ! [[ "$PID" =~ ^[0-9]+$ ]]; then
  echo "NURRADYO-CPU uygulama başlatılamadı"
  exit 0
fi
sleep 10
SAMPLES=""
for _ in 1 2 3 4 5; do
  SAMPLES="$SAMPLES $(ps -o %cpu= -p "$PID" | tr -d ' ')"
  sleep 2
done
echo "NURRADYO-CPU boşta (kayan yazılar açık), %:$SAMPLES"
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
