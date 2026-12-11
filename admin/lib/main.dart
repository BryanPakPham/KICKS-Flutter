import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'core/emulator_config.dart';
import 'core/theme.dart';
import 'core/widgets.dart';
import 'features/auth/access_denied_page.dart';
import 'features/auth/login_page.dart';
import 'features/auth/session.dart';
import 'features/shell/admin_shell.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Chỉ có tác dụng khi chạy với --dart-define=USE_EMULATOR=true
  await connectToEmulatorsIfEnabled();

  runApp(const KicksAdminApp());
}

class KicksAdminApp extends StatelessWidget {
  const KicksAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KICKS Admin',
      debugShowCheckedModeBanner: false,
      theme: buildAdminTheme(),
      home: const AuthGate(),
    );
  }
}

// Điều hướng theo trạng thái đăng nhập và vai trò (Custom Claims)
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final Stream<User?> _authStream = FirebaseAuth.instance.idTokenChanges();

  String? _uid;
  Future<StaffSession?>? _sessionFuture;

  Future<StaffSession?> _sessionFor(User user, {bool force = false}) {
    if (force || _uid != user.uid || _sessionFuture == null) {
      _uid = user.uid;
      _sessionFuture = StaffSession.load(user);
    }
    return _sessionFuture!;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: LoadingView());
        }

        final user = authSnapshot.data;

        if (user == null) {
          _uid = null;
          _sessionFuture = null;
          return const LoginPage();
        }

        return FutureBuilder<StaffSession?>(
          future: _sessionFor(user),
          builder: (context, sessionSnapshot) {
            if (sessionSnapshot.connectionState != ConnectionState.done) {
              return const Scaffold(body: LoadingView());
            }

            final session = sessionSnapshot.data;

            // Customer hoặc tài khoản đã bị thu hồi quyền => từ chối
            if (session == null) {
              return AccessDeniedPage(
                user: user,
                onRetry: () => setState(() {
                  _sessionFor(user, force: true);
                }),
              );
            }

            return AdminShell(
              key: ValueKey(session.user.uid),
              session: session,
            );
          },
        );
      },
    );
  }
}
