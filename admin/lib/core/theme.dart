import 'package:flutter/material.dart';

// Màu thương hiệu KICKS: đen - trắng, nhấn bằng các màu trạng thái
class AppColors {
  static const Color ink = Color(0xFF111111);
  static const Color background = Color(0xFFF4F5F7);
  static const Color border = Color(0xFFE3E5E8);
  static const Color muted = Color(0xFF6B7280);

  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);
  static const Color danger = Color(0xFFDC2626);
  static const Color info = Color(0xFF2563EB);
}

ThemeData buildAdminTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: const ColorScheme.light(
      primary: AppColors.ink,
      onPrimary: Colors.white,
      secondary: AppColors.ink,
      surface: Colors.white,
      error: AppColors.danger,
    ),
    dividerColor: AppColors.border,
  );
}

// Kiểu ô nhập dùng chung (không dùng InputDecorationTheme để tránh
// khác biệt giữa các phiên bản Flutter)
InputDecoration inputDec(String label, {String? hint, Widget? prefixIcon}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: prefixIcon,
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: AppColors.ink, width: 1.5),
    ),
  );
}

ButtonStyle primaryButton() {
  return FilledButton.styleFrom(
    backgroundColor: AppColors.ink,
    foregroundColor: Colors.white,
    minimumSize: const Size(0, 44),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  );
}

ButtonStyle dangerButton() {
  return FilledButton.styleFrom(
    backgroundColor: AppColors.danger,
    foregroundColor: Colors.white,
    minimumSize: const Size(0, 44),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  );
}
