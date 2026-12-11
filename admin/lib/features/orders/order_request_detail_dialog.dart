
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import '../../data/order_request_service.dart';

class OrderRequestDetailDialog extends StatefulWidget {
  final AdminOrderRequest request;

  const OrderRequestDetailDialog({
    super.key,
    required this.request,
  });

  @override
  State<OrderRequestDetailDialog> createState() =>
      _OrderRequestDetailDialogState();
}

class _OrderRequestDetailDialogState
    extends State<OrderRequestDetailDialog> {
  final OrderRequestService _service = OrderRequestService();
  final TextEditingController _noteController =
      TextEditingController();

  bool _busy = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  String _value(dynamic value) => value?.toString() ?? '';

  String _statusLabel(String status) {
    switch (status) {
      case 'approved':
        return 'Đã duyệt';
      case 'rejected':
        return 'Đã từ chối';
      default:
        return 'Chờ xử lý';
    }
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

  String _paymentLabel(String method) {
    switch (method) {
      case 'cod':
        return 'Thanh toán khi nhận hàng';
      case 'bank_transfer':
        return 'Chuyển khoản ngân hàng';
      case 'e_wallet':
        return 'Ví điện tử';
      default:
        return method;
    }
  }

  Future<void> _approve() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xác nhận duyệt đơn'),
        content: const Text(
          'Hệ thống sẽ tạo đơn hàng chính thức và trừ tồn kho '
          'theo giá và số lượng hiện tại trong Firestore. '
          'Bạn có chắc chắn muốn tiếp tục?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Duyệt đơn'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);

    try {
      await _service.approve(
        requestId: widget.request.id,
        reviewNote: _noteController.text.trim(),
      );

      if (!mounted) return;

      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Đã duyệt yêu cầu và tạo đơn hàng chính thức.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể duyệt đơn: $e')),
      );
    }
  }

  Future<void> _reject() async {
    final controller = TextEditingController();

    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Từ chối yêu cầu'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Lý do từ chối',
            hintText: 'Nhập lý do...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () {
              if (controller.text.trim().isEmpty) return;
              Navigator.pop(context, controller.text.trim());
            },
            child: const Text('Xác nhận từ chối'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (reason == null || !mounted) return;

    setState(() => _busy = true);

    try {
      await _service.reject(
        requestId: widget.request.id,
        reviewNote: reason,
      );

      if (!mounted) return;

      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Đã từ chối yêu cầu đặt hàng.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể từ chối đơn: $e')),
      );
    }
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _info(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 145,
            child: Text(
              label,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final address = request.address;

    final fullAddress = [
      address['streetAddress'],
      address['ward'],
      address['province'],
    ]
        .map(_value)
        .where((value) => value.trim().isNotEmpty)
        .join(', ');

    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('Chi tiết yêu cầu đặt hàng')),
          Chip(
            label: Text(_statusLabel(request.status)),
            backgroundColor: _statusColor(request.status)
                .withValues(alpha: 0.12),
            labelStyle: TextStyle(
              color: _statusColor(request.status),
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _info('Mã yêu cầu', request.id),
              _info('UID khách hàng', request.userId),
              _info('Email', request.customerEmail),
              _info(
                'Ngày đặt',
                request.createdAt == null
                    ? '—'
                    : formatDateTime(request.createdAt!),
              ),
              _info(
                'Thanh toán',
                _paymentLabel(request.paymentMethod),
              ),
              _info('Mã giảm giá', request.couponCode),

              _sectionTitle('Thông tin giao hàng'),
              _info('Người nhận', _value(address['fullName'])),
              _info('Điện thoại', _value(address['phoneNumber'])),
              _info('Địa chỉ', fullAddress),

              _sectionTitle('Sản phẩm'),
              ...request.items.asMap().entries.map((entry) {
                final item = entry.value;
                final quantity =
                    int.tryParse(_value(item['quantity'])) ?? 0;
                final price = item['estimatedUnitPrice'] is num
                    ? (item['estimatedUnitPrice'] as num).toDouble()
                    : 0.0;

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _value(item['name']),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Mã SP: ${_value(item['productCode'])} '
                          '• ID: ${_value(item['productId'])}',
                        ),
                        Text(
                          'Màu: ${_value(item['colorName'])} '
                          '• Size: ${_value(item['size'])}',
                        ),
                        Text('Số lượng: $quantity'),
                        Text(
                          'Giá khách dự kiến: ${formatPrice(price)}',
                        ),
                      ],
                    ),
                  ),
                );
              }),

              _sectionTitle('Ghi chú của khách hàng'),
              Text(
                request.note.isEmpty ? 'Không có' : request.note,
              ),

              if (!request.isPending) ...[
                _sectionTitle('Kết quả xử lý'),
                _info('Lý do / ghi chú', request.reviewNote),
                _info('Người xử lý', request.reviewedBy),
                _info(
                  'Thời gian xử lý',
                  request.reviewedAt == null
                      ? '—'
                      : formatDateTime(request.reviewedAt!),
                ),
                _info('Mã đơn chính thức', request.orderId ?? '—'),
              ],

              if (request.isPending) ...[
                _sectionTitle('Ghi chú của Admin'),
                TextField(
                  controller: _noteController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Ghi chú khi duyệt (không bắt buộc)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        if (request.isPending) ...[
          OutlinedButton(
            onPressed: _busy ? null : _reject,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            child: const Text('Từ chối'),
          ),
          FilledButton(
            onPressed: _busy ? null : _approve,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Duyệt đơn'),
          ),
        ],
      ],
    );
  }
}
