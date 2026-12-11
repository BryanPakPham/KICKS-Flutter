#!/usr/bin/env bash
# Nạp dữ liệu mẫu vào Emulator (emulator PHẢI đang chạy).
set -e
export GCLOUD_PROJECT="${KICKS_PROJECT:-kicks-flutter-dev}"
export FIRESTORE_EMULATOR_HOST=127.0.0.1:8080
export FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
cd "$(dirname "$0")"
[ -d node_modules ] || npm install
node seed-firestore.js
node create-super-admin.js --email admin@kicks.local --password Admin@123 --name "Super Admin" --force
echo "=== XONG. Đăng nhập Admin Web bằng admin@kicks.local / Admin@123 ==="
