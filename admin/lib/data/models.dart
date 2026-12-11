import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';

DateTime? _ts(dynamic value) => value is Timestamp ? value.toDate() : null;

double _num(dynamic value) => value is num ? value.toDouble() : 0;

int _int(dynamic value) => value is num ? value.toInt() : 0;

String _str(dynamic value) => value is String ? value : '';

// =====================================================================
// SẢN PHẨM
// =====================================================================
class AdminColor {
  final String name;
  final String sideImage;
  final String topImage;
  final List<String> sizes;

  const AdminColor({
    required this.name,
    required this.sideImage,
    required this.topImage,
    required this.sizes,
  });

  factory AdminColor.fromMap(Map<String, dynamic> data) {
    return AdminColor(
      name: _str(data['name']),
      sideImage: _str(data['sideImage']),
      topImage: _str(data['topImage']),
      sizes: ((data['sizes'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class AdminProduct {
  final int id;
  final String code;
  final String name;
  final String brand;
  final double price;
  final String description;
  final List<String> categories;
  final List<AdminColor> colors;
  final bool isActive;
  final String slug;

  const AdminProduct({
    required this.id,
    required this.code,
    required this.name,
    required this.brand,
    required this.price,
    required this.description,
    required this.categories,
    required this.colors,
    required this.isActive,
    required this.slug,
  });

  factory AdminProduct.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};

    return AdminProduct(
      id: data['id'] is num ? _int(data['id']) : (int.tryParse(doc.id) ?? 0),
      code: _str(data['productCode']),
      name: _str(data['name']),
      brand: _str(data['brand']),
      price: _num(data['price']),
      description: _str(data['description']),
      categories: ((data['categories'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      colors: ((data['colors'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => AdminColor.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      isActive: data['isActive'] != false,
      slug: _str(data['slug']),
    );
  }

  String get thumbnail => colors.isNotEmpty ? colors.first.sideImage : '';
}

// Tồn kho một biến thể (màu + size)
class AdminVariant {
  final String productId;
  final String id;
  final String color;
  final String size;
  final int stock;
  final String sku;

  const AdminVariant({
    required this.productId,
    required this.id,
    required this.color,
    required this.size,
    required this.stock,
    required this.sku,
  });

  factory AdminVariant.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};

    return AdminVariant(
      productId: doc.reference.parent.parent?.id ?? '',
      id: doc.id,
      color: _str(data['color']),
      size: _str(data['size']),
      stock: _int(data['stock']),
      sku: _str(data['sku']),
    );
  }
}

// =====================================================================
// ĐƠN HÀNG
// =====================================================================
class OrderStatuses {
  static const List<String> all = [
    'pending',
    'confirmed',
    'shipping',
    'delivered',
    'cancelled',
  ];

  static String label(String status) {
    switch (status) {
      case 'pending':
        return 'Chờ xác nhận';
      case 'confirmed':
        return 'Đã xác nhận';
      case 'shipping':
        return 'Đang giao hàng';
      case 'delivered':
        return 'Đã giao hàng';
      case 'cancelled':
        return 'Đã hủy';
      default:
        return status;
    }
  }

  static Color color(String status) {
    switch (status) {
      case 'pending':
        return AppColors.warning;
      case 'confirmed':
        return AppColors.info;
      case 'shipping':
        return const Color(0xFF7C3AED);
      case 'delivered':
        return AppColors.success;
      case 'cancelled':
        return AppColors.danger;
      default:
        return AppColors.muted;
    }
  }

  // Bước tiếp theo trong luồng hợp lệ (null = không còn)
  static String? next(String status) {
    switch (status) {
      case 'pending':
        return 'confirmed';
      case 'confirmed':
        return 'shipping';
      case 'shipping':
        return 'delivered';
      default:
        return null;
    }
  }

  static String nextActionLabel(String status) {
    switch (next(status)) {
      case 'confirmed':
        return 'Xác nhận đơn';
      case 'shipping':
        return 'Bắt đầu giao hàng';
      case 'delivered':
        return 'Đã giao thành công';
      default:
        return '';
    }
  }

  static String paymentMethodLabel(String method) {
    switch (method) {
      case 'cod':
        return 'Thanh toán khi nhận hàng (COD)';
      case 'bank_transfer':
        return 'Chuyển khoản ngân hàng';
      case 'e_wallet':
        return 'Ví điện tử';
      default:
        return method;
    }
  }

  static String paymentStatusLabel(String status) {
    switch (status) {
      case 'paid':
        return 'Đã thanh toán';
      case 'refunding':
        return 'Chờ hoàn tiền';
      default:
        return 'Chưa thanh toán';
    }
  }
}

class AdminOrderItem {
  final int productId;
  final String productCode;
  final String name;
  final String colorName;
  final String size;
  final String image;
  final double unitPrice;
  final int quantity;

  const AdminOrderItem({
    required this.productId,
    required this.productCode,
    required this.name,
    required this.colorName,
    required this.size,
    required this.image,
    required this.unitPrice,
    required this.quantity,
  });

  factory AdminOrderItem.fromMap(Map<String, dynamic> data) {
    return AdminOrderItem(
      productId: _int(data['productId']),
      productCode: _str(data['productCode']),
      name: _str(data['name']),
      colorName: _str(data['colorName']),
      size: _str(data['size']),
      image: _str(data['image']),
      unitPrice: _num(data['unitPrice']),
      quantity: _int(data['quantity']),
    );
  }

  double get lineTotal => unitPrice * quantity;
}

class AdminStatusEntry {
  final String status;
  final DateTime at;

  const AdminStatusEntry({required this.status, required this.at});
}

class AdminOrder {
  // Đơn nằm tại users/{ownerUid}/orders/{orderId}
  final String ownerUid;
  final String orderId;
  final String code;
  final String status;
  final List<AdminOrderItem> items;
  final double subtotal;
  final double shippingFee;
  final double discount;
  final double total;
  final String? couponCode;
  final String paymentMethod;
  final String paymentStatus;
  final String recipientName;
  final String phoneNumber;
  final String fullAddress;
  final String note;
  final String customerEmail;
  final DateTime createdAt;
  final List<AdminStatusEntry> history;
  final String? cancelReason;
  final bool stockDeducted;
  final bool stockRestored;

  const AdminOrder({
    required this.ownerUid,
    required this.orderId,
    required this.code,
    required this.status,
    required this.items,
    required this.subtotal,
    required this.shippingFee,
    required this.discount,
    required this.total,
    required this.couponCode,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.recipientName,
    required this.phoneNumber,
    required this.fullAddress,
    required this.note,
    required this.customerEmail,
    required this.createdAt,
    required this.history,
    required this.cancelReason,
    required this.stockDeducted,
    required this.stockRestored,
  });

  factory AdminOrder.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};

    final items = ((data['items'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => AdminOrderItem.fromMap(Map<String, dynamic>.from(e)))
        .toList();

    final history = ((data['history'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) {
      final m = Map<String, dynamic>.from(e);
      return AdminStatusEntry(
        status: _str(m['status']),
        at: _ts(m['at']) ?? DateTime.now(),
      );
    }).toList();

    return AdminOrder(
      // Đơn cũ chưa có userId => lấy từ đường dẫn
      ownerUid: _str(data['userId']).isNotEmpty
          ? _str(data['userId'])
          : (doc.reference.parent.parent?.id ?? ''),
      orderId: doc.id,
      code: _str(data['code']).isNotEmpty ? _str(data['code']) : doc.id,
      status: _str(data['status']),
      items: items,
      subtotal: _num(data['subtotal']),
      shippingFee: _num(data['shippingFee']),
      discount: _num(data['discount']),
      total: _num(data['total']),
      couponCode: data['couponCode'] as String?,
      paymentMethod: _str(data['paymentMethod']),
      paymentStatus: _str(data['paymentStatus']),
      recipientName: _str(data['recipientName']),
      phoneNumber: _str(data['phoneNumber']),
      fullAddress: _str(data['fullAddress']),
      note: _str(data['note']),
      customerEmail: _str(data['customerEmail']),
      createdAt: _ts(data['createdAt']) ?? DateTime.now(),
      history: history,
      cancelReason: data['cancelReason'] as String?,
      stockDeducted: data['stockDeducted'] == true,
      stockRestored: data['stockRestored'] == true,
    );
  }

  int get totalQuantity => items.fold<int>(0, (s, i) => s + i.quantity);

  DateTime? timeOf(String status) {
    for (final h in history) {
      if (h.status == status) return h.at;
    }
    return null;
  }

  // Ngày ghi nhận doanh thu: lúc giao thành công (nếu có)
  DateTime get revenueDate => timeOf('delivered') ?? createdAt;
}

// =====================================================================
// MÃ GIẢM GIÁ
// =====================================================================
class AdminCoupon {
  final String code;
  final String description;
  final String discountType;
  final double discountValue;
  final double minimumOrder;
  final double? maximumDiscount;
  final int usageLimit;
  final int usedCount;
  final DateTime? startAt;
  final DateTime? expiresAt;
  final bool isActive;

  const AdminCoupon({
    required this.code,
    required this.description,
    required this.discountType,
    required this.discountValue,
    required this.minimumOrder,
    required this.maximumDiscount,
    required this.usageLimit,
    required this.usedCount,
    required this.startAt,
    required this.expiresAt,
    required this.isActive,
  });

  factory AdminCoupon.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};

    return AdminCoupon(
      code: _str(data['code']).isNotEmpty ? _str(data['code']) : doc.id,
      description: _str(data['description']),
      discountType: _str(data['discountType']),
      discountValue: _num(data['discountValue']),
      minimumOrder: _num(data['minimumOrder']),
      maximumDiscount: data['maximumDiscount'] is num
          ? (data['maximumDiscount'] as num).toDouble()
          : null,
      usageLimit: _int(data['usageLimit']),
      usedCount: _int(data['usedCount']),
      startAt: _ts(data['startAt']),
      expiresAt: _ts(data['expiresAt']),
      isActive: data['isActive'] != false,
    );
  }

  static String typeLabel(String type) {
    switch (type) {
      case 'percent':
        return 'Giảm theo %';
      case 'fixed':
        return 'Giảm số tiền';
      case 'freeShipping':
        return 'Miễn phí vận chuyển';
      default:
        return type;
    }
  }

  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);

  bool get isExhausted => usageLimit > 0 && usedCount >= usageLimit;
}

// =====================================================================
// NGƯỜI DÙNG / NHẬT KÝ
// =====================================================================
class AdminUser {
  final String uid;
  final String fullName;
  final String email;
  final String phoneNumber;
  final String role; // customer | admin | super_admin
  final bool isActive;
  final DateTime? createdAt;

  const AdminUser({
    required this.uid,
    required this.fullName,
    required this.email,
    required this.phoneNumber,
    required this.role,
    required this.isActive,
    required this.createdAt,
  });

  factory AdminUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};

    return AdminUser(
      uid: doc.id,
      fullName: _str(data['fullName']),
      email: _str(data['email']),
      phoneNumber: _str(data['phoneNumber']),
      role: _str(data['role']).isEmpty ? 'customer' : _str(data['role']),
      isActive: data['isActive'] != false,
      createdAt: _ts(data['createdAt']),
    );
  }

  bool get isStaff => role == 'admin' || role == 'super_admin';

  static String roleLabel(String role) {
    switch (role) {
      case 'super_admin':
        return 'Super Admin';
      case 'admin':
        return 'Admin';
      default:
        return 'Khách hàng';
    }
  }
}

class AuditLogEntry {
  final String id;
  final String actorUid;
  final String actorEmail;
  final String actorRole;
  final String action;
  final String targetType;
  final String targetId;
  final dynamic oldValue;
  final dynamic newValue;
  final DateTime? createdAt;

  const AuditLogEntry({
    required this.id,
    required this.actorUid,
    required this.actorEmail,
    required this.actorRole,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.oldValue,
    required this.newValue,
    required this.createdAt,
  });

  factory AuditLogEntry.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};

    return AuditLogEntry(
      id: doc.id,
      actorUid: _str(data['actorUid']),
      actorEmail: _str(data['actorEmail']),
      actorRole: _str(data['actorRole']),
      action: _str(data['action']),
      targetType: _str(data['targetType']),
      targetId: _str(data['targetId']),
      oldValue: data['oldValue'],
      newValue: data['newValue'],
      createdAt: _ts(data['createdAt']),
    );
  }

  static String actionLabel(String action) {
    switch (action) {
      case 'grant_admin':
        return 'Cấp quyền Admin';
      case 'revoke_admin':
        return 'Thu hồi quyền Admin';
      case 'suspend_admin':
        return 'Tạm khóa Admin';
      case 'activate_admin':
        return 'Mở khóa Admin';
      case 'init_super_admin':
        return 'Khởi tạo Super Admin';
      case 'create_product':
        return 'Thêm sản phẩm';
      case 'update_product':
        return 'Sửa sản phẩm';
      case 'update_inventory':
        return 'Cập nhật tồn kho';
      case 'update_order_status':
        return 'Cập nhật trạng thái đơn';
      case 'cancel_order':
        return 'Hủy đơn hàng';
      case 'create_coupon':
        return 'Tạo mã giảm giá';
      case 'update_coupon':
        return 'Sửa mã giảm giá';
      case 'create_category':
        return 'Thêm danh mục';
      case 'rename_category':
        return 'Đổi tên danh mục';
      case 'delete_category':
        return 'Xóa danh mục';
      default:
        return action;
    }
  }
}


class AdminOrderRequest {
  final String id;
  final String userId;
  final String customerEmail;
  final String status;
  final String paymentMethod;
  final String couponCode;
  final String note;
  final String reviewNote;
  final String? orderId;
  final DateTime? createdAt;
  final DateTime? reviewedAt;
  final String reviewedBy;
  final Map<String, dynamic> address;
  final List<Map<String, dynamic>> items;

  const AdminOrderRequest({
    required this.id,
    required this.userId,
    required this.customerEmail,
    required this.status,
    required this.paymentMethod,
    required this.couponCode,
    required this.note,
    required this.reviewNote,
    required this.orderId,
    required this.createdAt,
    required this.reviewedAt,
    required this.reviewedBy,
    required this.address,
    required this.items,
  });

  factory AdminOrderRequest.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};

    final rawAddress = data['address'];
    final rawItems = data['items'];

    return AdminOrderRequest(
      id: doc.id,
      userId: _str(data['userId']),
      customerEmail: _str(data['customerEmail']),
      status: _str(data['status']).isEmpty
          ? 'pending'
          : _str(data['status']),
      paymentMethod: _str(data['paymentMethod']),
      couponCode: _str(data['couponCode']),
      note: _str(data['note']),
      reviewNote: _str(data['reviewNote']),
      orderId: data['orderId'] is String
          ? data['orderId'] as String
          : null,
      createdAt: _ts(data['createdAt']),
      reviewedAt: _ts(data['reviewedAt']),
      reviewedBy: _str(data['reviewedBy']),
      address: rawAddress is Map
          ? Map<String, dynamic>.from(rawAddress)
          : <String, dynamic>{},
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[],
    );
  }

  bool get isPending => status == 'pending';

  bool get isApproved => status == 'approved';

  bool get isRejected => status == 'rejected';
}
