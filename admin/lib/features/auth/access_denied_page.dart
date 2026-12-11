import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';

// Hiển thị khi đăng nhập bằng tài khoản không có quyền quản trị
class AccessDeniedPage extends StatelessWidget {
  final User user;
  final VoidCallback onRetry;

  const AccessDeniedPage({
    super.key,
    required this.user,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: Center(
        child: Container(
          width: 460,
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 48, color: AppColors.danger),
              const SizedBox(height: 14),
              const Text(
                'KHÔNG CÓ QUYỀN TRUY CẬP',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                'Tài khoản ${user.email ?? ''} không có quyền quản trị '
                'hoặc quyền đã bị thu hồi / tạm khóa.\n\n'
                'Nếu bạn vừa được cấp quyền, hãy bấm "Kiểm tra lại" '
                'hoặc đăng xuất và đăng nhập lại.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, height: 1.5),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: onRetry,
                    child: const Text('Kiểm tra lại'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    style: primaryButton(),
                    onPressed: () => FirebaseAuth.instance.signOut(),
                    child: const Text('Đăng xuất'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
