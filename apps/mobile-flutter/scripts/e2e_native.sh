#!/usr/bin/env bash
# On-device native pipeline check against scripts/mock_backend.py (no real
# backend, no real key). Needs a running emulator.
#   scripts/e2e_native.sh [-d emulator-5554]
set -euo pipefail
APP=app.trace.money
FLUTTER="${FLUTTER:-flutter}"
adb wait-for-device
rm -f build/mock_requests.jsonl
python3 scripts/mock_backend.py 3999 &
MOCK=$!
trap 'kill $MOCK 2>/dev/null || true' EXIT

(
  # Wait until the app is installed by `flutter test`, then grant and send.
  until adb shell pm list packages | grep -q "$APP"; do sleep 2; done
  adb shell pm grant "$APP" android.permission.RECEIVE_SMS || true
  sleep 40
  adb emu sms send VM-HDFCBK "Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678"
  adb emu sms send 9876543210 "Sent you Rs 250 for dinner, paid"
  adb emu sms send VM-HDFCBK "482913 is your OTP for a transaction of Rs 250.00. Do not share."
) &

"$FLUTTER" test integration_test/native_bridge_test.dart "$@"
echo "--- requests seen by the mock (build/mock_requests.jsonl):"
cat build/mock_requests.jsonl
