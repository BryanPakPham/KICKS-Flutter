// Khởi tạo Admin SDK cho các script.
// Cách 1 (thật): đặt GOOGLE_APPLICATION_CREDENTIALS trỏ tới file service account JSON
//                (tải từ Firebase Console > Project settings > Service accounts).
//                KHÔNG commit file này và KHÔNG đưa vào app Flutter.
// Cách 2 (emulator): đặt FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 và FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
const admin = require('firebase-admin');

const projectId =
  process.env.GCLOUD_PROJECT || process.env.FIREBASE_PROJECT_ID || 'kicks-flutter-dev';

admin.initializeApp({ projectId });

const usingEmulator = !!process.env.FIRESTORE_EMULATOR_HOST;
if (!usingEmulator && !process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.error(
    '\n[LỖI] Chưa cấu hình thông tin xác thực.\n' +
      'Hãy đặt biến môi trường GOOGLE_APPLICATION_CREDENTIALS trỏ tới file service account JSON,\n' +
      'hoặc chạy với Firebase Emulator (FIRESTORE_EMULATOR_HOST, FIREBASE_AUTH_EMULATOR_HOST).\n',
  );
  process.exit(1);
}

console.log(
  `Project: ${projectId} | Chế độ: ${usingEmulator ? 'EMULATOR' : 'PRODUCTION (dữ liệu thật)'}`,
);

function parseArgs(argv) {
  const out = {};
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith('--')) {
      const key = a.slice(2);
      const next = argv[i + 1];
      if (next === undefined || next.startsWith('--')) out[key] = true;
      else {
        out[key] = next;
        i++;
      }
    }
  }
  return out;
}

// Phải khớp functions/src/logic.ts và lib/Models/cart_item.dart
function variantId(color, size) {
  return `${color}_${size}`.replace(/[^A-Za-z0-9_-]/g, '-');
}

module.exports = { admin, parseArgs, variantId };
