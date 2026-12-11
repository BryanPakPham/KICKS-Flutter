
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../Models/address.dart';
import '../Models/cart_item.dart';
import '../Models/coupon.dart';
import '../Models/order.dart';

class OrderService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  CollectionReference<Map<String, dynamic>> get _orders {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Vui lòng đăng nhập để xem đơn hàng.');
    }

    return _firestore.collection('users').doc(user.uid).collection('orders');
  }

  CollectionReference<Map<String, dynamic>> get _requests {
    return _firestore.collection('order_requests');
  }

  static String newRequestId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();

    return List.generate(
      24,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }

  String _messageOf(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'unauthenticated':
        return 'Vui lòng đăng nhập lại.';
      case 'unavailable':
      case 'deadline-exceeded':
        return 'Không kết nối được máy chủ. Vui lòng thử lại.';
      case 'not-found':
        return e.message?.isNotEmpty == true
            ? e.message!
            : 'Chức năng chưa được triển khai trên máy chủ.';
      case 'internal':
      case 'unknown':
        return 'Máy chủ gặp lỗi. Vui lòng thử lại sau.';
      default:
        return e.message ?? 'Đã xảy ra lỗi.';
    }
  }

  // Tạo yêu cầu đặt hàng, chưa tạo đơn hàng chính thức.
  Future<String> placeOrder({
    required List<CartItem> items,
    required ShippingAddress address,
    required PaymentMethod paymentMethod,
    required String requestId,
    Coupon? coupon,
    String note = '',
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Vui lòng đăng nhập trước khi đặt hàng.');
    }

    if (items.isEmpty) {
      throw StateError('Giỏ hàng đang trống.');
    }

    if (items.length > 20) {
      throw StateError('Giỏ hàng vượt quá số lượng sản phẩm cho phép.');
    }

    for (final item in items) {
      if (item.quantity < 1 || item.quantity > 10) {
        throw StateError('Số lượng sản phẩm không hợp lệ.');
      }
    }

    final requestRef = _requests.doc(requestId);

    try {
      await _firestore.runTransaction((transaction) async {
        final existing = await transaction.get(requestRef);

        if (existing.exists) {
          final existingUserId = existing.data()?['userId'];

          if (existingUserId != user.uid) {
            throw StateError('Mã yêu cầu đã được sử dụng.');
          }

          // Yêu cầu đã tồn tại của chính người dùng:
          // không tạo bản ghi trùng khi gửi lại.
          return;
        }

        transaction.set(requestRef, {
          'userId': user.uid,
          'customerEmail': user.email ?? '',
          'items': items.map((item) {
            return {
              'productId': item.productId,
              'productCode': item.productCode,
              'name': item.name,
              'colorName': item.colorName,
              'size': item.size,
              'image': item.image,
              'estimatedUnitPrice': item.unitPrice,
              'quantity': item.quantity,
            };
          }).toList(),
          'address': {
            'fullName': address.fullName,
            'phoneNumber': address.phoneNumber,
            'streetAddress': address.streetAddress,
            'ward': address.ward,
            'province': address.province,
          },
          'paymentMethod': paymentMethod.key,
          'couponCode': coupon?.code ?? '',
          'note': note.trim(),
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
          'reviewedAt': null,
          'reviewedBy': null,
          'reviewNote': '',
          'orderId': null,
        });
      });

      return requestId;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw StateError(
          'Bạn không có quyền tạo yêu cầu đặt hàng. '
          'Vui lòng kiểm tra Firestore Rules.',
        );
      }

      throw StateError(e.message ?? 'Không thể gửi yêu cầu đặt hàng.');
    }
  }

  // Theo dõi danh sách yêu cầu đặt hàng của người dùng.
  Stream<List<Map<String, dynamic>>> watchOrderRequests() {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Vui lòng đăng nhập để xem yêu cầu đặt hàng.');
    }

    return _requests
        .where('userId', isEqualTo: user.uid)
        .snapshots()
        .map((snapshot) {
      final requests = snapshot.docs.map((doc) {
        return <String, dynamic>{
          ...doc.data(),
          'id': doc.id,
        };
      }).toList();

      requests.sort((a, b) {
        final aTime = a['createdAt'];
        final bTime = b['createdAt'];

        final aDate = aTime is Timestamp
            ? aTime.toDate()
            : DateTime.fromMillisecondsSinceEpoch(0);

        final bDate = bTime is Timestamp
            ? bTime.toDate()
            : DateTime.fromMillisecondsSinceEpoch(0);

        return bDate.compareTo(aDate);
      });

      return requests;
    });
  }

  // Theo dõi chi tiết một yêu cầu đặt hàng.
  Stream<Map<String, dynamic>?> watchOrderRequest(String requestId) {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Vui lòng đăng nhập để xem yêu cầu đặt hàng.');
    }

    return _requests.doc(requestId).snapshots().map((snapshot) {
      if (!snapshot.exists) return null;

      final data = snapshot.data()!;

      if (data['userId'] != user.uid) {
        return null;
      }

      return <String, dynamic>{
        ...data,
        'id': snapshot.id,
      };
    });
  }

  // Theo dõi danh sách đơn hàng chính thức.
  Stream<List<AppOrder>> watchOrders() {
    return _orders
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map(AppOrder.fromFirestore).toList();
    });
  }

  // Theo dõi một đơn hàng chính thức.
  Stream<AppOrder?> watchOrder(String orderId) {
    return _orders.doc(orderId).snapshots().map((snapshot) {
      if (!snapshot.exists) return null;
      return AppOrder.fromFirestore(snapshot);
    });
  }

  // Hủy đơn hàng cũ - vẫn đang gọi Cloud Function.
  // Chức năng này chưa hoạt động trên Firebase Spark.
  Future<void> cancelOrder(String orderId, String reason) async {
    try {
      await _functions.httpsCallable('cancelOrder').call(
        <String, dynamic>{
          'orderId': orderId,
          'reason': reason,
        },
      );
    } on FirebaseFunctionsException catch (e) {
      throw StateError(_messageOf(e));
    }
  }
}
