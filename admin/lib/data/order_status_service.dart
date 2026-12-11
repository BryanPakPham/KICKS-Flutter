import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/functions_api.dart';

class OrderStatusService {
  OrderStatusService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  Future<void> advance({
    required String ownerUid,
    required String orderId,
    required String nextStatus,
  }) async {
    if (_auth.currentUser == null) {
      throw AdminException('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.');
    }

    final orderRef = _db
        .collection('users')
        .doc(ownerUid)
        .collection('orders')
        .doc(orderId);

    try {
      await _db.runTransaction((transaction) async {
        final snapshot = await transaction.get(orderRef);

        if (!snapshot.exists) {
          throw AdminException('Không tìm thấy đơn hàng.');
        }

        final data = snapshot.data()!;
        final currentStatus = data['status']?.toString() ?? '';

        const transitions = {
          'pending': 'confirmed',
          'confirmed': 'shipping',
          'shipping': 'delivered',
        };

        if (transitions[currentStatus] != nextStatus) {
          throw AdminException(
            'Không thể chuyển từ "$currentStatus" sang "$nextStatus".',
          );
        }

        final update = <String, dynamic>{
          'status': nextStatus,
          'history': FieldValue.arrayUnion([
            {
              'status': nextStatus,
              'at': Timestamp.now(),
            },
          ]),
          'updatedAt': FieldValue.serverTimestamp(),
        };

        // COD được đánh dấu đã thanh toán khi giao thành công.
        if (nextStatus == 'delivered' &&
            data['paymentMethod'] == 'cod') {
          update['paymentStatus'] = 'paid';
        }

        transaction.update(orderRef, update);
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw AdminException('Không có quyền cập nhật đơn hàng. Hãy kiểm tra Firestore Rules.');
      }
      throw AdminException(e.message ?? 'Không thể cập nhật đơn hàng.');
    }
  }
}
