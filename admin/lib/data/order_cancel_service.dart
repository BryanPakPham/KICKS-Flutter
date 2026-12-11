
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/functions_api.dart';

class OrderCancelService {
  OrderCancelService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String _variantId(String color, String size) {
    return '${color}_$size'.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '-',
    );
  }

  Future<void> cancel({
    required String ownerUid,
    required String orderId,
    required String reason,
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw AdminException(
        'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
      );
    }

    final cleanReason = reason.trim();

    if (cleanReason.isEmpty || cleanReason.length > 200) {
      throw AdminException('Lý do hủy phải có từ 1 đến 200 ký tự.');
    }

    final orderRef = _db
        .collection('users')
        .doc(ownerUid)
        .collection('orders')
        .doc(orderId);

    try {
      await _db.runTransaction((transaction) async {
        // 1. Đọc đơn hàng.
        final orderSnapshot = await transaction.get(orderRef);

        if (!orderSnapshot.exists) {
          throw AdminException('Không tìm thấy đơn hàng.');
        }

        final order = orderSnapshot.data()!;
        final status = order['status']?.toString() ?? '';

        if (status == 'cancelled') {
          return;
        }

        if (status == 'delivered') {
          throw AdminException('Không thể hủy đơn đã giao thành công.');
        }

        if (!['pending', 'confirmed', 'shipping'].contains(status)) {
          throw AdminException('Trạng thái đơn hàng không hợp lệ.');
        }

        final needRestore = order['stockDeducted'] == true &&
            order['stockRestored'] != true;

        final rawItems = order['items'];

        if (needRestore && rawItems is! List) {
          throw AdminException('Dữ liệu sản phẩm trong đơn không hợp lệ.');
        }

        final items = needRestore
            ? (rawItems as List)
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList()
            : <Map<String, dynamic>>[];

        // 2. Chuẩn bị các biến thể cần hoàn kho.
        final quantities = <String, int>{};
        final variantRefs = <String, DocumentReference<Map<String, dynamic>>>{};

        for (final item in items) {
          final productId = item['productId'];
          final color = item['colorName']?.toString() ?? '';
          final size = item['size']?.toString() ?? '';
          final quantity = item['quantity'];

          if (productId == null ||
              color.isEmpty ||
              size.isEmpty ||
              quantity is! int ||
              quantity <= 0) {
            throw AdminException('Thông tin sản phẩm trong đơn không hợp lệ.');
          }

          final variantId = _variantId(color, size);
          final key = '$productId|$variantId';

          quantities[key] = (quantities[key] ?? 0) + quantity;

          variantRefs[key] = _db
              .collection('products')
              .doc(productId.toString())
              .collection('variants')
              .doc(variantId);
        }

        // 3. Đọc toàn bộ biến thể trước khi ghi.
        final variantSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};

        for (final entry in variantRefs.entries) {
          variantSnapshots[entry.key] =
              await transaction.get(entry.value);
        }

        // 4. Đọc coupon nếu đơn có dùng coupon.
        final couponCode = order['couponCode']?.toString() ?? '';
        final couponRef = needRestore && couponCode.isNotEmpty
            ? _db.collection('coupons').doc(couponCode)
            : null;

        DocumentSnapshot<Map<String, dynamic>>? couponSnapshot;

        if (couponRef != null) {
          couponSnapshot = await transaction.get(couponRef);
        }

        // 5. Hoàn tồn kho.
        if (needRestore) {
          for (final entry in variantRefs.entries) {
            final snapshot = variantSnapshots[entry.key]!;

            if (!snapshot.exists) {
              throw AdminException(
                'Không tìm thấy biến thể ${entry.key}. '
                'Không thể hoàn kho an toàn.',
              );
            }

            transaction.update(entry.value, {
              'stock': FieldValue.increment(quantities[entry.key]!),
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }

          // Hoàn lại lượt sử dụng coupon.
          if (couponRef != null) {
            if (couponSnapshot == null || !couponSnapshot.exists) {
              throw AdminException(
                'Không tìm thấy coupon "$couponCode". '
                'Không thể hủy đơn an toàn.',
              );
            }

            final usedCount = couponSnapshot.data()?['usedCount'];

            if (usedCount is! int || usedCount <= 0) {
              throw AdminException(
                'Lượt sử dụng coupon "$couponCode" không hợp lệ. '
                'Không thể hủy đơn an toàn.',
              );
            }

            transaction.update(couponRef, {
              'usedCount': FieldValue.increment(-1),
            });
          }
        }

        // 6. Cập nhật trạng thái đơn.
        final now = Timestamp.now();

        final update = <String, dynamic>{
          'status': 'cancelled',
          'cancelReason': cleanReason,
          'cancelledAt': now,
          'cancelledBy': user.uid,
          'history': FieldValue.arrayUnion([
            {
              'status': 'cancelled',
              'at': now,
            },
          ]),
          'updatedAt': FieldValue.serverTimestamp(),
        };

        if (needRestore) {
          update['stockRestored'] = true;
        }

        if (order['paymentStatus'] == 'paid') {
          update['paymentStatus'] = 'refunding';
        }

        transaction.update(orderRef, update);
      });
    } on AdminException {
      rethrow;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw AdminException(
          'Không có quyền hủy đơn hoặc hoàn kho. '
          'Hãy kiểm tra Firestore Rules.',
        );
      }

      throw AdminException(
        e.message ?? 'Không thể hủy đơn hàng.',
      );
    }
  }
}
