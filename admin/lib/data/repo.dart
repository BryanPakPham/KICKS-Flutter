import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'models.dart';

// Giữ một kết nối Firestore dùng chung cho nhiều trang, phát lại giá trị
// mới nhất cho trang mở sau => không đọc lại dữ liệu mỗi lần chuyển trang.
class Live<T> {
  final Stream<T> Function() _factory;

  StreamSubscription<T>? _sub;
  final StreamController<T> _controller = StreamController<T>.broadcast();

  T? _last;
  bool _hasValue = false;
  Object? _error;

  Live(this._factory);

  // Tạo một lần duy nhất để StreamBuilder không đăng ký lại mỗi lần build
  late final Stream<T> stream = Stream<T>.multi((controller) {
    _ensureStarted();

    if (_hasValue) {
      controller.add(_last as T);
    } else if (_error != null) {
      controller.addError(_error!);
    }

    final sub = _controller.stream.listen(
      controller.add,
      onError: controller.addError,
    );

    controller.onCancel = sub.cancel;
  });

  void _ensureStarted() {
    _sub ??= _factory().listen(
      (value) {
        _last = value;
        _hasValue = true;
        _error = null;
        _controller.add(value);
      },
      onError: (Object error, StackTrace stackTrace) {
        _error = error;
        _controller.addError(error, stackTrace);
      },
    );
  }

  // Thử lại sau lỗi (ví dụ vừa được cấp quyền)
  void restart() {
    _sub?.cancel();
    _sub = null;
    _error = null;
    _ensureStarted();
  }

  void dispose() {
    _sub?.cancel();
    _controller.close();
  }
}

class AdminRepo {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  late final Live<List<AdminProduct>> products = Live(
    () => _db.collection('products').snapshots().map((snap) {
      final list = snap.docs.map(AdminProduct.fromDoc).toList();
      list.sort((a, b) => a.id.compareTo(b.id));
      return list;
    }),
  );

  // Tồn kho toàn hệ thống (collectionGroup)
  late final Live<List<AdminVariant>> variants = Live(
    () => _db
        .collectionGroup('variants')
        .snapshots()
        .map((snap) => snap.docs.map(AdminVariant.fromDoc).toList()),
  );

  // Đơn hàng toàn hệ thống: 1000 đơn mới nhất
  late final Live<List<AdminOrder>> orders = Live(
    () => _db
        .collectionGroup('orders')
        .orderBy('createdAt', descending: true)
        .limit(1000)
        .snapshots()
        .map((snap) => snap.docs.map(AdminOrder.fromDoc).toList()),
  );

// Yêu cầu đặt hàng từ khách hàng đang chờ Admin xử lý.
  late final Live<List<AdminOrderRequest>> orderRequests = Live(
    () => _db.collection('order_requests').snapshots().map((snap) {
      final list = snap.docs.map(AdminOrderRequest.fromDoc).toList();

      list.sort((a, b) {
        final ad = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bd = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });

      return list;
    }),
  );

  late final Live<List<AdminUser>> users = Live(
    () => _db.collection('users').limit(2000).snapshots().map((snap) {
      final list = snap.docs.map(AdminUser.fromDoc).toList();
      list.sort((a, b) {
        final ad = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bd = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });
      return list;
    }),
  );

  late final Live<List<AdminCoupon>> coupons = Live(
    () => _db.collection('coupons').snapshots().map((snap) {
      final list = snap.docs.map(AdminCoupon.fromDoc).toList();
      list.sort((a, b) => a.code.compareTo(b.code));
      return list;
    }),
  );

  late final Live<List<CategoryItem>> categories = Live(
    () => _db.collection('categories').snapshots().map((snap) {
      final list = snap.docs
          .map(
            (d) => CategoryItem(
              name: (d.data()['name'] as String?) ?? '',
              sortOrder: (d.data()['sortOrder'] as num?)?.toInt() ?? 100,
            ),
          )
          .where((c) => c.name.isNotEmpty)
          .toList();
      list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return list;
    }),
  );

  // Nhật ký quản trị (chỉ Super Admin đọc được theo Security Rules)
  Stream<List<AuditLogEntry>> auditLogs() {
    return _db
        .collection('audit_logs')
        .orderBy('createdAt', descending: true)
        .limit(300)
        .snapshots()
        .map((snap) => snap.docs.map(AuditLogEntry.fromDoc).toList());
  }

  void dispose() {
    products.dispose();
    variants.dispose();
    orders.dispose();
    orderRequests.dispose();
    users.dispose();
    coupons.dispose();
    categories.dispose();
  }
}

class CategoryItem {
  final String name;
  final int sortOrder;

  const CategoryItem({required this.name, required this.sortOrder});
}
