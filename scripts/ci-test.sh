#!/bin/bash
# Derlenmiş testleri verilen simülatörde çalıştırır.
#   scripts/ci-test.sh <UDID> <etiket> [xcodebuild'e ek seçenekler...]
# Ekran görüntüleri ci-output/<etiket>/ klasörüne, tam günlük ci-output/<etiket>-test.log dosyasına yazılır.
set -uo pipefail

UDID="$1"
LABEL="$2"
shift 2

mkdir -p "ci-output/$LABEL"
xcrun simctl bootstatus "$UDID" -b >/dev/null

TEST_RUNNER_SCREENSHOT_DIR="$PWD/ci-output/$LABEL" \
xcodebuild test-without-building \
  -project NurRadyo.xcodeproj -scheme NurRadyo \
  -destination "platform=iOS Simulator,id=$UDID" \
  -derivedDataPath build/dd \
  -resultBundlePath "build/$LABEL.xcresult" \
  -parallel-testing-enabled NO \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 240 \
  "$@" > "ci-output/$LABEL-test.log" 2>&1
STATUS=$?

grep -E "^Test (Case|Suite) .*(passed|failed|skipped)|error:|XCTAssert|NURRADYO-|Executed [0-9]+ tests|\*\* TEST" "ci-output/$LABEL-test.log" \
  | grep -v "^Test Suite .*started" || true
if [ $STATUS -ne 0 ]; then
  echo "::group::$LABEL: günlüğün son 150 satırı"
  tail -150 "ci-output/$LABEL-test.log"
  echo "::endgroup::"
fi
exit $STATUS
