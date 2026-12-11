#!/usr/bin/env bash
# Khởi động Firebase Emulator (Auth + Firestore + Functions + giao diện web).
# Dữ liệu được lưu vào emulator-data khi tắt (Ctrl+C) và nạp lại lần sau.
# Project khác: KICKS_PROJECT=<projectId> ./emulator-start.sh
set -e
KICKS_PROJECT="${KICKS_PROJECT:-kicks-flutter-dev}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

( cd "$ROOT/functions" && npm install && npm run build )

cd "$ROOT"
IMPORT=""
if [ -f emulator-data/firebase-export-metadata.json ]; then IMPORT="--import=emulator-data"; fi

echo "=== Emulator UI: http://localhost:4000  (Ctrl+C để tắt và lưu dữ liệu) ==="
firebase emulators:start --project "$KICKS_PROJECT" $IMPORT --export-on-exit=emulator-data
