
import 'package:flutter/material.dart';
import '../utils/color_label.dart';

import '../Models/order_request.dart';
import '../services/order_service.dart';
import '../utils/format.dart';

class OrderRequestDetailScreen extends StatefulWidget {
  final String requestId;

  const OrderRequestDetailScreen({
    super.key,
    required this.requestId,
  });

  @override
  State<OrderRequestDetailScreen> createState() =>
      _OrderRequestDetailScreenState();
}

class _OrderRequestDetailScreenState
    extends State<OrderRequestDetailScreen> {
  late final Stream<Map<String, dynamic>?> _requestStream;

  @override
  void initState() {
    super.initState();
    _requestStream =
        OrderService().watchOrderRequest(widget.requestId);
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'approved':
        return Icons.check_circle_outline;
      case 'rejected':
        return Icons.cancel_outlined;
      default:
        return Icons.hourglass_top;
    }
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 125,
            child: Text(
              label,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? 'Chưa có thông tin' : value,
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.black),
        title: const Text(
          'CHI TIẾT YÊU CẦU',
          style: TextStyle(
            color: Colors.black,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: _requestStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Không thể tải thông tin yêu cầu'),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.black),
            );
          }

          final data = snapshot.data;

          if (data == null) {
            return const Center(
              child: Text('Không tìm thấy yêu cầu đặt hàng'),
            );
          }

          final request = OrderRequest.fromMap(
            widget.requestId,
            data,
          );

          final color = _statusColor(request.status);

          final address =
              data['address'] as Map<String, dynamic>? ?? {};

          final items = data['items'] as List<dynamic>? ?? [];

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: color.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        _statusIcon(request.status),
                        color: color,
                        size: 42,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        request.statusLabel,
                        style: TextStyle(
                          color: color,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Admin sẽ kiểm tra và xử lý yêu cầu đặt hàng của bạn.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                const Text(
                  'THÔNG TIN YÊU CẦU',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),

                _infoRow('Mã yêu cầu', request.id),
                _infoRow('Email', request.customerEmail),
                _infoRow(
                  'Ngày gửi',
                  request.createdAt == null
                      ? 'Đang cập nhật'
                      : formatDateTime(request.createdAt!),
                ),
                _infoRow('Thanh toán', request.paymentMethod),
                _infoRow('Mã giảm giá', request.couponCode),

                if (request.orderId != null &&
                    request.orderId!.isNotEmpty)
                  _infoRow('Mã đơn hàng', request.orderId!),

                if (request.reviewedAt != null)
                  _infoRow(
                    'Ngày xử lý',
                    formatDateTime(request.reviewedAt!),
                  ),

                if (request.reviewNote.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'PHẢN HỒI TỪ ADMIN',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(request.reviewNote),
                  ),
                ],

                const SizedBox(height: 24),

                const Text(
                  'THÔNG TIN GIAO HÀNG',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),

                _infoRow(
                  'Người nhận',
                  address['fullName']?.toString() ?? '',
                ),
                _infoRow(
                  'Số điện thoại',
                  address['phoneNumber']?.toString() ?? '',
                ),
                _infoRow(
                  'Địa chỉ',
                  [
                    address['streetAddress'],
                    address['ward'],
                    address['province'],
                  ]
                      .where((e) => e != null && e.toString().isNotEmpty)
                      .join(', '),
                ),

                const SizedBox(height: 24),

                const Text(
                  'SẢN PHẨM YÊU CẦU',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),

                ...items.map((item) {
                  final product =
                      Map<String, dynamic>.from(item as Map);

                  final name =
                      product['name']?.toString() ?? 'Sản phẩm';

                  final colorName =
                      product['colorName']?.toString() ?? '';

                  final size =
                      product['size']?.toString() ?? '';

                  final quantity =
                      product['quantity']?.toString() ?? '1';

                  final price =
                      product['estimatedUnitPrice'] as num? ?? 0;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade200),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text('Màu: ${colorLabel(colorName)} | Size: $size'),
                        Text('Số lượng: $quantity'),
                        Text(
                          'Giá tham khảo: ${formatPrice(price)}',
                          style: const TextStyle(
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                if (request.note.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'GHI CHÚ',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(request.note),
                ],

                const SizedBox(height: 24),
                const Text(
                  'Lưu ý: Giá sản phẩm hiển thị ở đây chỉ mang tính tham khảo. '
                  'Đơn hàng chính thức và số lượng tồn kho chỉ được xác nhận '
                  'sau khi Admin duyệt yêu cầu.',
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
