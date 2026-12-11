import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

// =====================================================================
// CHẠY VỚI FIREBASE EMULATOR (không cần gói Blaze, không cần thẻ)
//
// Bật bằng cờ khi chạy app:
//   flutter run --dart-define=USE_EMULATOR=true
// Không có cờ => dùng Firebase thật như bình thường.
//
// Tùy chọn: máy thật Android cần địa chỉ IP của máy tính:
//   --dart-define=EMULATOR_HOST=192.168.1.10
// =====================================================================
const bool kUseEmulator = bool.fromEnvironment('USE_EMULATOR');

const String _hostOverride = String.fromEnvironment('EMULATOR_HOST');

String _emulatorHost() {
  if (_hostOverride.isNotEmpty) return _hostOverride;

  // Máy ảo Android thấy máy tính qua địa chỉ đặc biệt 10.0.2.2
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return '10.0.2.2';
  }

  return '127.0.0.1';
}

// Gọi ngay sau Firebase.initializeApp()
Future<void> connectToEmulatorsIfEnabled() async {
  if (!kUseEmulator) return;

  final host = _emulatorHost();

  // Cổng khớp với "emulators" trong firebase.json
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  FirebaseFunctions.instance.useFunctionsEmulator(host, 5001);

  debugPrint('>>> ĐANG DÙNG FIREBASE EMULATOR tại $host (dữ liệu chỉ nằm trên máy)');
}
