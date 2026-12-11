
import 'package:cloud_firestore/cloud_firestore.dart';

class OrderRequest {
  final String id;
  final String userId;
  final String status;
  final String customerEmail;
  final String paymentMethod;
  final String couponCode;
  final String note;
  final String reviewNote;
  final String? orderId;
  final DateTime? createdAt;
  final DateTime? reviewedAt;

  OrderRequest({
    required this.id,
    required this.userId,
    required this.status,
    required this.customerEmail,
    required this.paymentMethod,
    required this.couponCode,
    required this.note,
    required this.reviewNote,
    this.orderId,
    this.createdAt,
    this.reviewedAt,
  });

  factory OrderRequest.fromMap(
    String id,
    Map<String, dynamic> data,
  ) {
    DateTime? readDate(dynamic value) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      return null;
    }

    return OrderRequest(
      id: id,
      userId: data['userId']?.toString() ?? '',
      status: data['status']?.toString() ?? 'pending',
      customerEmail: data['customerEmail']?.toString() ?? '',
      paymentMethod: data['paymentMethod']?.toString() ?? '',
      couponCode: data['couponCode']?.toString() ?? '',
      note: data['note']?.toString() ?? '',
      reviewNote: data['reviewNote']?.toString() ?? '',
      orderId: data['orderId']?.toString(),
      createdAt: readDate(data['createdAt']),
      reviewedAt: readDate(data['reviewedAt']),
    );
  }

  String get statusLabel {
    switch (status) {
      case 'pending':
        return 'Đang chờ duyệt';
      case 'approved':
        return 'Đã duyệt';
      case 'rejected':
        return 'Đã từ chối';
      default:
        return 'Không xác định';
    }
  }
}
