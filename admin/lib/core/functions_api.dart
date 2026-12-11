import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'spark_api.dart';

// Lỗi hiển thị cho người dùng (đã dịch từ lỗi Cloud Functions)
class AdminException implements Exception {
  final String message;
  AdminException(this.message);

  @override
  String toString() => message;
}

// Gọi Cloud Functions. Mọi thao tác ghi dữ liệu nhạy cảm đều đi qua đây;
// quyền được kiểm tra lại ở máy chủ.
class AdminApi {
  AdminApi._();

  // Vùng mặc định us-central1, khớp với setGlobalOptions trong functions/src/index.ts
  static final FirebaseFunctions _functions = FirebaseFunctions.instance;

  static Future<Map<String, dynamic>> call(
    String name,
    Map<String, dynamic> data,
  ) async {
    try {
      if (SparkApi.supports(name)) {
        return await SparkApi.call(name, data);
      }
      if (['grantAdmin', 'revokeAdmin', 'setStaffActive', 'lookupUserByEmail'].contains(name)) {
        throw AdminException('Quản lý nhân viên cần máy chủ tin cậy; hãy thao tác qua Firebase Console.');
      }
      final result = await _functions.httpsCallable(name).call(data);
      final raw = result.data;
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw AdminException(_message(e));
    } on FirebaseException catch (e) {
      throw AdminException(e.code == 'permission-denied'
          ? 'Không có quyền ghi Firestore. Kiểm tra Custom Claims và Firestore Rules.'
          : 'Firestore: ${e.message ?? e.code}');
    } on StateError catch (e) {
      throw AdminException(e.message);
    }
  }

  static String _message(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'unauthenticated':
        return 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
      case 'permission-denied':
        return e.message ?? 'Bạn không có quyền thực hiện thao tác này.';
      case 'unavailable':
      case 'deadline-exceeded':
        return 'Không kết nối được máy chủ. Vui lòng thử lại.';
      case 'internal':
      case 'unknown':
        return 'Máy chủ gặp lỗi. Vui lòng thử lại sau.';
      case 'not-found':
        return e.message ??
            'Không tìm thấy dữ liệu (hoặc Cloud Function chưa được triển khai).';
      default:
        return e.message ?? 'Đã xảy ra lỗi. Vui lòng thử lại.';
    }
  }
}
