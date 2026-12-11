import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/format.dart';

enum CouponType { percent, fixed, freeShipping }

class Coupon {
  final String code;
  final String description;
  final CouponType type;

  // percent: phần trăm giảm | fixed: số tiền giảm | freeShipping: không dùng
  final double value;

  // Giá trị đơn hàng tối thiểu để áp dụng
  final double minOrder;

  // Mức giảm tối đa (chỉ dùng cho loại percent), null = không giới hạn
  final double? maxDiscount;

  // Giới hạn lượt dùng (0 = không giới hạn) và số lượt đã dùng
  final int usageLimit;
  final int usedCount;

  // Thời hạn sử dụng (null = không giới hạn)
  final DateTime? startAt;
  final DateTime? expiresAt;

  final bool isActive;

  const Coupon({
    required this.code,
    required this.description,
    required this.type,
    this.value = 0,
    this.minOrder = 0,
    this.maxDiscount,
    this.usageLimit = 0,
    this.usedCount = 0,
    this.startAt,
    this.expiresAt,
    this.isActive = true,
  });

  // Đọc từ coupons/{CODE}
  factory Coupon.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? {};

    CouponType type;
    switch (data['discountType']) {
      case 'percent':
        type = CouponType.percent;
        break;
      case 'freeShipping':
        type = CouponType.freeShipping;
        break;
      default:
        type = CouponType.fixed;
    }

    return Coupon(
      code: data['code'] as String? ?? document.id,
      description: data['description'] as String? ?? '',
      type: type,
      value: (data['discountValue'] as num?)?.toDouble() ?? 0,
      minOrder: (data['minimumOrder'] as num?)?.toDouble() ?? 0,
      maxDiscount: (data['maximumDiscount'] as num?)?.toDouble(),
      usageLimit: (data['usageLimit'] as num?)?.toInt() ?? 0,
      usedCount: (data['usedCount'] as num?)?.toInt() ?? 0,
      startAt: (data['startAt'] as Timestamp?)?.toDate(),
      expiresAt: (data['expiresAt'] as Timestamp?)?.toDate(),
      isActive: data['isActive'] as bool? ?? true,
    );
  }

  // Trả về null nếu hợp lệ, ngược lại trả về lý do không hợp lệ
  String? validate(double subtotal) {
    final now = DateTime.now();

    if (!isActive) {
      return 'Mã giảm giá $code đã bị khóa';
    }

    if (startAt != null && now.isBefore(startAt!)) {
      return 'Mã giảm giá $code chưa đến thời gian áp dụng';
    }

    if (expiresAt != null && now.isAfter(expiresAt!)) {
      return 'Mã giảm giá $code đã hết hạn';
    }

    if (usageLimit > 0 && usedCount >= usageLimit) {
      return 'Mã giảm giá $code đã hết lượt sử dụng';
    }

    if (subtotal < minOrder) {
      return 'Đơn hàng tối thiểu ${formatPrice(minOrder)} '
          'để dùng mã $code';
    }

    return null;
  }

  // Số tiền được giảm trực tiếp trên tiền hàng
  double discountOn(double subtotal) {
    if (validate(subtotal) != null) return 0;

    switch (type) {
      case CouponType.percent:
        final raw = subtotal * value / 100;
        final capped = (maxDiscount == null || maxDiscount! <= 0)
            ? raw
            : (raw > maxDiscount! ? maxDiscount! : raw);
        return capped.roundToDouble();
      case CouponType.fixed:
        return value > subtotal ? subtotal : value;
      case CouponType.freeShipping:
        return 0;
    }
  }

  bool get isFreeShipping => type == CouponType.freeShipping;
}
