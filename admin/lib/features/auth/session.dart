import 'package:firebase_auth/firebase_auth.dart';

// Phiên làm việc của nhân viên (Admin / Super Admin).
// Vai trò lấy từ Custom Claims trong ID token. Đây chỉ để ẩn/hiện giao diện;
// quyền thật được kiểm tra lại ở Firestore Rules và Cloud Functions.
class StaffSession {
  final User user;
  final String role; // 'admin' | 'super_admin'

  const StaffSession(this.user, this.role);

  bool get isSuperAdmin => role == 'super_admin';

  String get roleLabel => isSuperAdmin ? 'Super Admin' : 'Admin';

  String get displayName {
    final name = user.displayName;
    if (name != null && name.isNotEmpty) return name;
    return user.email ?? user.uid;
  }

  // Trả về null nếu tài khoản không phải nhân viên (hoặc đã bị khóa).
  // forceRefresh = true để nhận claims mới nhất sau khi được cấp/thu hồi quyền.
  static Future<StaffSession?> load(User user) async {
    final token = await user.getIdTokenResult(true);
    final claims = token.claims ?? const <String, dynamic>{};

    final role = claims['role'];
    final active = claims['active'] != false;

    if (active && (role == 'admin' || role == 'super_admin')) {
      return StaffSession(user, role as String);
    }
    return null;
  }
}
