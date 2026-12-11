
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class OrderRequestService {
  OrderRequestService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  static const int _shippingFee = 30000;
  static const int _freeShippingThreshold = 2000000;
  static const int _maxLines = 20;
  static const int _maxQtyPerLine = 10;

  String get _reviewerUid {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Admin chưa đăng nhập.');
    }
    return user.uid;
  }

  String _variantId(String color, String size) {
    return '${color}_$size'.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '-',
    );
  }

  String _generateOrderCode(DateTime now) {
    final d = now.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');

    final date =
        '${two(d.year % 100)}${two(d.month)}${two(d.day)}';

    final suffix = Random.secure()
        .nextInt(10000)
        .toString()
        .padLeft(4, '0');

    return 'KS$date-$suffix';
  }

  DateTime? _dateFrom(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  String _string(dynamic value) => value?.toString() ?? '';

  num _number(dynamic value, String field) {
    if (value is num) return value;
    throw StateError('Dữ liệu $field không hợp lệ.');
  }

  Future<void> approve({
    required String requestId,
    String reviewNote = '',
  }) async {
    final reviewerUid = _reviewerUid;

    final requestRef =
        _db.collection('order_requests').doc(requestId);

    final requestSnapshot = await requestRef.get();
    if (!requestSnapshot.exists) {
      throw StateError('Không tìm thấy yêu cầu đặt hàng.');
    }

    final requestData = requestSnapshot.data()!;
    final userId = _string(requestData['userId']);

    if (userId.isEmpty) {
      throw StateError('Yêu cầu không có userId hợp lệ.');
    }

    final orderRef = _db
        .collection('users')
        .doc(userId)
        .collection('orders')
        .doc(requestId);

    final orderCode = _generateOrderCode(DateTime.now());

    await _db.runTransaction((transaction) async {
      // 1. Đọc yêu cầu và kiểm tra trạng thái.
      final requestSnap = await transaction.get(requestRef);

      if (!requestSnap.exists) {
        throw StateError('Yêu cầu đặt hàng không còn tồn tại.');
      }

      final request = requestSnap.data()!;
      if (_string(request['status']) != 'pending') {
        throw StateError('Yêu cầu này đã được xử lý.');
      }

      final uid = _string(request['userId']);
      if (uid != userId || uid.isEmpty) {
        throw StateError('Thông tin người đặt hàng không hợp lệ.');
      }

      // 2. Kiểm tra danh sách sản phẩm.
      final rawItems = request['items'];
      if (rawItems is! List || rawItems.isEmpty) {
        throw StateError('Yêu cầu không có sản phẩm.');
      }
      if (rawItems.length > _maxLines) {
        throw StateError('Đơn hàng vượt quá số dòng sản phẩm cho phép.');
      }

      // Gộp các dòng trùng biến thể.
      final lines = <String, Map<String, dynamic>>{};

      for (final raw in rawItems) {
        if (raw is! Map) {
          throw StateError('Dữ liệu sản phẩm không hợp lệ.');
        }

        final item = Map<String, dynamic>.from(raw);
        final productId = int.tryParse(
          _string(item['productId']),
        );
        final color = _string(item['colorName']);
        final size = _string(item['size']);
        final quantity = int.tryParse(
          _string(item['quantity']),
        );

        if (productId == null ||
            productId <= 0 ||
            color.isEmpty ||
            size.isEmpty ||
            quantity == null ||
            quantity <= 0) {
          throw StateError('Thông tin sản phẩm không hợp lệ.');
        }

        final vid = _variantId(color, size);
        final key = '$productId|$vid';

        if (lines.containsKey(key)) {
          final combined =
              (lines[key]!['quantity'] as int) + quantity;

          if (combined > _maxQtyPerLine) {
            throw StateError(
              'Một biến thể không được vượt quá $_maxQtyPerLine sản phẩm.',
            );
          }

          lines[key]!['quantity'] = combined;
        } else {
          if (quantity > _maxQtyPerLine) {
            throw StateError(
              'Một biến thể không được vượt quá $_maxQtyPerLine sản phẩm.',
            );
          }

          lines[key] = {
            'productId': productId,
            'colorName': color,
            'size': size,
            'quantity': quantity,
            'variantId': vid,
          };
        }
      }

      final lineList = lines.values.toList();

      // 3. Chuẩn bị các document cần đọc.
      final productIds = lineList
          .map((line) => line['productId'] as int)
          .toSet()
          .toList();

      final productRefs = {
        for (final id in productIds)
          id: _db.collection('products').doc('$id'),
      };

      final variantRefs = {
        for (final line in lineList)
          '${line['productId']}|${line['variantId']}':
              _db
                  .collection('products')
                  .doc('${line['productId']}')
                  .collection('variants')
                  .doc('${line['variantId']}'),
      };

      final couponCode =
          _string(request['couponCode']).trim().toUpperCase();

      final couponRef = couponCode.isEmpty
          ? null
          : _db.collection('coupons').doc(couponCode);

      // 4. Đọc tất cả dữ liệu trước khi ghi.
      final productData = <int, Map<String, dynamic>>{};

      for (final entry in productRefs.entries) {
        final snap = await transaction.get(entry.value);
        if (!snap.exists) {
          throw StateError('Sản phẩm ${entry.key} không còn tồn tại.');
        }
        productData[entry.key] = snap.data()!;
      }

      final variantData =
          <String, Map<String, dynamic>>{};

      for (final entry in variantRefs.entries) {
        final snap = await transaction.get(entry.value);
        if (!snap.exists) {
          throw StateError('Biến thể sản phẩm không còn tồn tại.');
        }
        variantData[entry.key] = snap.data()!;
      }

      final orderAlreadyExists =
          await transaction.get(orderRef);

      if (orderAlreadyExists.exists) {
        throw StateError(
          'Đơn hàng chính thức đã tồn tại. Không thể duyệt trùng.',
        );
      }

      Map<String, dynamic>? coupon;
      if (couponRef != null) {
        final couponSnap = await transaction.get(couponRef);
        if (!couponSnap.exists) {
          throw StateError('Mã giảm giá không còn tồn tại.');
        }
        coupon = couponSnap.data()!;
      }

      // 5. Kiểm tra sản phẩm, biến thể, tồn kho và tạo item.
      final orderItems = <Map<String, dynamic>>[];

      for (final line in lineList) {
        final productId = line['productId'] as int;
        final colorName = line['colorName'] as String;
        final size = line['size'] as String;
        final quantity = line['quantity'] as int;
        final key = '$productId|${line['variantId']}';

        final product = productData[productId]!;
        final variant = variantData[key]!;

        final name = _string(product['name']);

        if (product['isActive'] == false) {
          throw StateError('Sản phẩm "$name" đã ngừng kinh doanh.');
        }

        final colors = product['colors'];
        if (colors is! List) {
          throw StateError('Dữ liệu màu sản phẩm "$name" không hợp lệ.');
        }

        Map<String, dynamic>? selectedColor;

        for (final rawColor in colors) {
          if (rawColor is Map &&
              _string(rawColor['name']) == colorName) {
            selectedColor =
                Map<String, dynamic>.from(rawColor);
            break;
          }
        }

        final sizes = selectedColor?['sizes'];

        if (selectedColor == null ||
            sizes is! List ||
            !sizes.contains(size)) {
          throw StateError(
            'Sản phẩm "$name" không có màu $colorName, size $size.',
          );
        }

        final stock = _number(
          variant['stock'],
          'tồn kho',
        ).toInt();

        if (stock < quantity) {
          throw StateError(
            stock <= 0
                ? '"$name" ($colorName, size $size) đã hết hàng.'
                : '"$name" ($colorName, size $size) chỉ còn $stock sản phẩm.',
          );
        }

        final price = _number(
          product['price'],
          'giá sản phẩm',
        ).toDouble();

        if (price < 0) {
          throw StateError('Giá sản phẩm không hợp lệ.');
        }

        orderItems.add({
          'productId': productId,
          'productCode': _string(product['productCode']),
          'name': name,
          'colorName': colorName,
          'size': size,
          'image': _string(selectedColor['sideImage']),
          'unitPrice': price,
          'quantity': quantity,
        });
      }

      // 6. Tính giá từ dữ liệu Firestore.
      final subtotal = orderItems.fold<double>(
        0,
        (totalAmount, item) =>
            totalAmount +
            (item['unitPrice'] as double) *
                (item['quantity'] as int),
      );

      var discount = 0.0;
      var shippingFee =
          subtotal > 0 && subtotal < _freeShippingThreshold
              ? _shippingFee.toDouble()
              : 0.0;

      if (coupon != null) {
        final now = DateTime.now();

        final isActive = coupon['isActive'] != false;
        final startAt = _dateFrom(coupon['startAt']);
        final expiresAt = _dateFrom(coupon['expiresAt']);
        final usageLimit =
            _number(coupon['usageLimit'] ?? 0, 'usageLimit').toInt();
        final usedCount =
            _number(coupon['usedCount'] ?? 0, 'usedCount').toInt();
        final minimumOrder =
            _number(coupon['minimumOrder'] ?? 0, 'minimumOrder')
                .toDouble();

        if (!isActive) {
          throw StateError('Mã giảm giá đã bị khóa.');
        }
        if (startAt != null && now.isBefore(startAt)) {
          throw StateError('Mã giảm giá chưa đến thời gian áp dụng.');
        }
        if (expiresAt != null && now.isAfter(expiresAt)) {
          throw StateError('Mã giảm giá đã hết hạn.');
        }
        if (usageLimit > 0 && usedCount >= usageLimit) {
          throw StateError('Mã giảm giá đã hết lượt sử dụng.');
        }
        if (subtotal < minimumOrder) {
          throw StateError('Đơn hàng chưa đạt giá trị tối thiểu của coupon.');
        }

        final type = _string(coupon['discountType']);
        final value =
            _number(coupon['discountValue'] ?? 0, 'discountValue')
                .toDouble();

        if (type == 'percent') {
          final rawDiscount = subtotal * value / 100;
          final maximum =
              _number(coupon['maximumDiscount'] ?? 0, 'maximumDiscount')
                  .toDouble();

          final capped = maximum > 0 && rawDiscount > maximum
              ? maximum
              : rawDiscount;

          discount = capped.roundToDouble();
        } else if (type == 'fixed') {
          discount = min(value, subtotal);
        } else if (type == 'freeShipping') {
          shippingFee = 0;
        } else {
          throw StateError('Loại mã giảm giá không hợp lệ.');
        }
      }

      final total =
          max(0.0, subtotal + shippingFee - discount);

      // 7. Kiểm tra địa chỉ và phương thức thanh toán.
      final rawAddress = request['address'];
      if (rawAddress is! Map) {
        throw StateError('Địa chỉ giao hàng không hợp lệ.');
      }

      final address = Map<String, dynamic>.from(rawAddress);

      final recipientName = _string(address['fullName']);
      final phoneNumber = _string(address['phoneNumber']);

      if (recipientName.trim().isEmpty ||
          phoneNumber.trim().isEmpty ||
          _string(address['streetAddress']).trim().isEmpty ||
          _string(address['province']).trim().isEmpty) {
        throw StateError('Thông tin giao hàng chưa đầy đủ.');
      }

      final paymentMethod = _string(request['paymentMethod']);

      if (!['cod', 'bank_transfer', 'e_wallet']
          .contains(paymentMethod)) {
        throw StateError('Phương thức thanh toán không hợp lệ.');
      }

      // 8. Bắt đầu ghi dữ liệu.
      final now = Timestamp.now();

      for (final line in lineList) {
        final key = '${line['productId']}|${line['variantId']}';
        final variant = variantData[key]!;
        final oldStock =
            _number(variant['stock'], 'tồn kho').toInt();
        final quantity = line['quantity'] as int;

        transaction.update(variantRefs[key]!, {
          'stock': oldStock - quantity,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      if (couponRef != null && coupon != null) {
        transaction.update(couponRef, {
          'usedCount': FieldValue.increment(1),
        });
      }

      final fullAddress = [
        address['streetAddress'],
        address['ward'],
        address['province'],
      ]
          .map(_string)
          .where((part) => part.trim().isNotEmpty)
          .join(', ');

      transaction.set(orderRef, {
        'userId': userId,
        'customerEmail': _string(request['customerEmail']),
        'requestId': requestId,
        'code': orderCode,
        'items': orderItems,
        'subtotal': subtotal,
        'shippingFee': shippingFee,
        'discount': discount,
        'total': total,
        'couponCode': couponRef == null ? null : couponCode,
        'paymentMethod': paymentMethod,
        'paymentStatus': 'unpaid',
        'status': 'pending',
        'history': [
          {'status': 'pending', 'at': now},
        ],
        'recipientName': recipientName,
        'phoneNumber': phoneNumber,
        'fullAddress': fullAddress,
        'note': _string(request['note']),
        'createdAt': now,
        'stockDeducted': true,
        'stockRestored': false,
      });

      transaction.update(requestRef, {
        'status': 'approved',
        'reviewedAt': now,
        'reviewedBy': reviewerUid,
        'reviewNote': reviewNote.trim(),
        'orderId': requestId,
      });
    });
  }

  Future<void> reject({
    required String requestId,
    required String reviewNote,
  }) async {
    final reviewerUid = _reviewerUid;

    if (reviewNote.trim().isEmpty) {
      throw ArgumentError('Vui lòng nhập lý do từ chối.');
    }

    final requestRef =
        _db.collection('order_requests').doc(requestId);

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(requestRef);

      if (!snapshot.exists) {
        throw StateError('Không tìm thấy yêu cầu đặt hàng.');
      }

      final data = snapshot.data()!;

      if (_string(data['status']) != 'pending') {
        throw StateError('Yêu cầu này đã được xử lý.');
      }

      transaction.update(requestRef, {
        'status': 'rejected',
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': reviewerUid,
        'reviewNote': reviewNote.trim(),
        'orderId': null,
      });
    });
  }
}
