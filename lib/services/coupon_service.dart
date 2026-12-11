import 'package:cloud_firestore/cloud_firestore.dart';

import '../Models/coupon.dart';

// Mã giảm giá lưu trên Firestore (coupons/{CODE}).
// Khách chỉ đọc được mã đang hoạt động. Server kiểm tra lại khi đặt hàng.
class CouponService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Tìm mã theo code (không phân biệt hoa thường). Không có => null.
  Future<Coupon?> findByCode(String input) async {
    final code = input.trim().toUpperCase();

    if (code.isEmpty) return null;

    try {
      final snapshot =
          await _firestore.collection('coupons').doc(code).get();

      if (!snapshot.exists) return null;

      return Coupon.fromFirestore(snapshot);
    } on FirebaseException {
      // Mã đã bị khóa hoặc không có quyền đọc => coi như không tồn tại
      return null;
    }
  }

  // Danh sách mã đang hoạt động để khách chọn nhanh
  Future<List<Coupon>> fetchActiveCoupons() async {
    try {
      final snapshot = await _firestore
          .collection('coupons')
          .where('isActive', isEqualTo: true)
          .get();

      final coupons = snapshot.docs.map(Coupon.fromFirestore).toList();

      coupons.sort((a, b) => a.code.compareTo(b.code));
      return coupons;
    } on FirebaseException {
      return [];
    }
  }
}
