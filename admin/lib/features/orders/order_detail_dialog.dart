import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/functions_api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/order_status_service.dart';
import '../../data/order_cancel_service.dart';

// Chi tiết đơn hàng + thao tác cập nhật trạng thái / hủy đơn.
// Nhận Stream để hiển thị dữ liệu mới nhất sau mỗi thao tác.
class OrderDetailDialog extends StatefulWidget {
  final Stream<List<AdminOrder>> ordersStream;
  final AdminOrder initial;

  const OrderDetailDialog({
    super.key,
    required this.ordersStream,
    required this.initial,
  });

  @override
  State<OrderDetailDialog> createState() => _OrderDetailDialogState();
}

class _OrderDetailDialogState extends State<OrderDetailDialog> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      await action();
    } on AdminException catch (e) {
      if (!mounted) return;
      showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _advance(AdminOrder order) async {
    final next = OrderStatuses.next(order.status);
    if (next == null) return;

    final ok = await confirmDialog(
      context,
      title: OrderStatuses.nextActionLabel(order.status),
      message: 'Chuyển đơn #${order.code} sang trạng thái '
          '"${OrderStatuses.label(next)}"?',
    );
    if (!ok) return;

    await _run(() async {
      await OrderStatusService().advance(
        ownerUid: order.ownerUid,
        orderId: order.orderId,
        nextStatus: next,
      );
      if (!mounted) return;
      showSnack(context, 'Đã cập nhật trạng thái đơn');
    });
  }

  Future<void> _cancel(AdminOrder order) async {
    final reason = await promptDialog(
      context,
      title: 'Hủy đơn #${order.code}',
      label: 'Lý do hủy đơn',
      confirmText: 'Hủy đơn hàng',
      initialValue: 'Hủy bởi quản trị viên',
      danger: true,
    );
    if (reason == null || !mounted) return;

    await _run(() async {
      await OrderCancelService().cancel(
        ownerUid: order.ownerUid,
        orderId: order.orderId,
        reason: reason,
      );
      if (!mounted) return;
      showSnack(
        context,
        order.stockDeducted
            ? 'Đã hủy đơn và hoàn tồn kho'
            : 'Đã hủy đơn',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 820),
        child: StreamBuilder<List<AdminOrder>>(
          stream: widget.ordersStream,
          builder: (context, snapshot) {
            // Lấy bản mới nhất của đơn; nếu chưa có thì dùng bản ban đầu
            var order = widget.initial;
            for (final o in snapshot.data ?? const <AdminOrder>[]) {
              if (o.ownerUid == widget.initial.ownerUid &&
                  o.orderId == widget.initial.orderId) {
                order = o;
                break;
              }
            }

            return _body(order);
          },
        ),
      ),
    );
  }

  Widget _section(String title, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(k, style: const TextStyle(color: AppColors.muted)),
          ),
          Expanded(child: Text(v)),
        ],
      ),
    );
  }

  Widget _body(AdminOrder order) {
    final next = OrderStatuses.next(order.status);
    final canCancel =
        order.status != 'delivered' && order.status != 'cancelled';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 12, 12),
          child: Row(
            children: [
              Text(
                'Đơn #${order.code}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 12),
              Pill(
                OrderStatuses.label(order.status),
                color: OrderStatuses.color(order.status),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _section(
                  'Khách hàng & giao hàng',
                  Column(
                    children: [
                      _kv('Người nhận', order.recipientName),
                      _kv('Số điện thoại', order.phoneNumber),
                      _kv('Địa chỉ', order.fullAddress),
                      if (order.customerEmail.isNotEmpty)
                        _kv('Email tài khoản', order.customerEmail),
                      if (order.note.isNotEmpty) _kv('Ghi chú', order.note),
                      _kv('Ngày đặt', formatDateTime(order.createdAt)),
                    ],
                  ),
                ),
                _section(
                  'Sản phẩm',
                  Column(
                    children: order.items.map((item) {
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: ProductThumb(item.image),
                        title: Text(item.name),
                        subtitle: Text(
                          '${item.colorName} • Size ${item.size} • '
                          'x${item.quantity}',
                        ),
                        trailing: Text(formatPrice(item.lineTotal)),
                      );
                    }).toList(),
                  ),
                ),
                _section(
                  'Thanh toán',
                  Column(
                    children: [
                      _kv(
                        'Phương thức',
                        OrderStatuses.paymentMethodLabel(order.paymentMethod),
                      ),
                      _kv(
                        'Trạng thái',
                        OrderStatuses.paymentStatusLabel(order.paymentStatus),
                      ),
                      _kv('Tạm tính', formatPrice(order.subtotal)),
                      _kv(
                        'Phí vận chuyển',
                        order.shippingFee == 0
                            ? 'Miễn phí'
                            : formatPrice(order.shippingFee),
                      ),
                      if (order.discount > 0)
                        _kv(
                          'Giảm giá (${order.couponCode ?? ''})',
                          '-${formatPrice(order.discount)}',
                        ),
                      _kv('TỔNG CỘNG', formatPrice(order.total)),
                    ],
                  ),
                ),
                _section(
                  'Lịch sử trạng thái',
                  Column(
                    children: order.history.map((h) {
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(
                          Icons.circle,
                          size: 12,
                          color: OrderStatuses.color(h.status),
                        ),
                        title: Text(OrderStatuses.label(h.status)),
                        trailing: Text(
                          formatDateTime(h.at),
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                if (order.status == 'cancelled' && order.cancelReason != null)
                  _section(
                    'Lý do hủy',
                    Text(order.cancelReason!),
                  ),
                if (!order.stockDeducted && order.status != 'cancelled')
                  const Text(
                    'Đơn tạo trước khi có quản lý tồn kho: hủy đơn này sẽ '
                    'không hoàn kho (vì chưa từng trừ kho).',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (canCancel)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: _busy ? null : () => _cancel(order),
                  child: const Text('Hủy đơn hàng'),
                ),
              const SizedBox(width: 12),
              if (next != null)
                FilledButton(
                  style: primaryButton(),
                  onPressed: _busy ? null : () => _advance(order),
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(OrderStatuses.nextActionLabel(order.status)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
