#!/usr/bin/env bash
# Emulator end-to-end: backend on the host at :3000, app in the emulator
# reaching it through 10.0.2.2 (debug build only allows this cleartext host).
#
#   E2E_KEY=etk_... [E2E_SERVER=http://10.0.2.2:3000] scripts/e2e_emulator.sh
set -euo pipefail
: "${E2E_KEY:?set E2E_KEY to an API key created in the local web app}"
E2E_SERVER="${E2E_SERVER:-http://10.0.2.2:3000}"
APP=app.trace.money
FLUTTER="${FLUTTER:-flutter}"

adb wait-for-device
"$FLUTTER" build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell pm grant "$APP" android.permission.RECEIVE_SMS

(
  sleep 45
  adb emu sms send VM-HDFCBK "Rs 250.00 debited from A/c XX1234 on 26-09-26 to VPA swiggy@icici. UPI Ref 426912345678"
  sleep 2
  adb emu sms send 9876543210 "Sent you Rs 250 for dinner"
) &

"$FLUTTER" test integration_test/capture_flow_test.dart \
  --dart-define=E2E_SERVER="$E2E_SERVER" --dart-define=E2E_KEY="$E2E_KEY"
