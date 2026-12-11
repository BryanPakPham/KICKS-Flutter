
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import 'config/emulator_config.dart';
import 'firebase_options.dart';
import 'screens/main_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Chỉ có tác dụng khi chạy với --dart-define=USE_EMULATOR=true
  await connectToEmulatorsIfEnabled();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: MainScreen(),
    );
  }
}
