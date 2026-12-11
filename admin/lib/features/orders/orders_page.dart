
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import 'order_detail_dialog.dart';
import 'order_request_detail_dialog.dart';

class OrdersPage extends StatefulWidget {
  final AdminRepo repo;

  const OrdersPage({super.key, required this.repo});

  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  String _search = '';
  String _status = 'all';
  DateTimeRange? _range;
  bool _showRequests = false;

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _range,
    );
    if (picked != null) setState(() => _range = picked);
  }

  void _open(AdminOrder order) {
    showDialog<void>(
      context: context,
      builder: (_) => OrderDetailDialog(
        ordersStream: widget.repo.orders.stream,
        initial: order,
      ),
    );
  }

  void _openRequest(AdminOrderRequest request) {
    showDialog<void>(
      context: context,
      builder: (_) => OrderRequestDetailDialog(request: request),
    );
  }

  Widget _buildTabs(int orderCount, int requestCount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: Text('Đơn hàng ($orderCount)'),
            selected: !_showRequests,
            onSelected: (_) {
              setState(() {
                _showRequests = false;
                _search = '';
                _status = 'all';
                _range = null;
              });
            },
          ),
          ChoiceChip(
            label: Text('Yêu cầu đặt hàng ($requestCount)'),
            selected: _showRequests,
            onSelected: (_) {
              setState(() {
                _showRequests = true;
                _search = '';
                _status = 'all';
                _range = null;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOrders() {
    final repo = widget.repo;

    return LiveBuilder<List<AdminOrder>>(
      stream: repo.orders.stream,
      onRetry: repo.orders.restart,
      builder: (context, orders) {
        final query = _search.trim().toLowerCase();

        final filtered = orders.where((o) {
          if (_status != 'all' && o.status != _status) return false;

          if (_range != null) {
            final start = DateTime(
              _range!.start.year,
              _range!.start.month,
              _range!.start.day,
            );
            final end = DateTime(
              _range!.end.year,
              _range!.end.month,
              _range!.end.day,
              23,
              59,
              59,
            );
            if (o.createdAt.isBefore(start) || o.createdAt.isAfter(end)) {
              return false;
            }
          }

          if (query.isEmpty) return true;
          return o.code.toLowerCase().contains(query) ||
              o.recipientName.toLowerCase().contains(query) ||
              o.customerEmail.toLowerCase().contains(query) ||
              o.phoneNumber.contains(query);
        }).toList();

        final counts = <String, int>{};
        for (final o in orders) {
          counts[o.status] = (counts[o.status] ?? 0) + 1;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text('Tất cả (${orders.length})'),
                  selected: _status == 'all',
                  onSelected: (_) => setState(() => _status = 'all'),
                ),
                ...OrderStatuses.all.map(
                  (s) => ChoiceChip(
                    label: Text(
                      '${OrderStatuses.label(s)} (${counts[s] ?? 0})',
                    ),
                    selected: _status == s,
                    onSelected: (_) => setState(() => _status = s),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildFilters(),
            const SizedBox(height: 16),
            PagedTable<AdminOrder>(
              items: filtered,
              emptyMessage: 'Không có đơn hàng phù hợp',
              columns: const [
                DataColumn(label: Text('Mã đơn')),
                DataColumn(label: Text('Khách hàng')),
                DataColumn(label: Text('Ngày đặt')),
                DataColumn(label: Text('SP'), numeric: true),
                DataColumn(label: Text('Tổng tiền'), numeric: true),
                DataColumn(label: Text('Thanh toán')),
                DataColumn(label: Text('Trạng thái')),
                DataColumn(label: Text('')),
              ],
              rowBuilder: (o) {
                return DataRow(
                  onSelectChanged: (_) => _open(o),
                  cells: [
                    DataCell(
                      Text(
                        '#${o.code}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DataCell(
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(o.recipientName),
                          if (o.customerEmail.isNotEmpty)
                            Text(
                              o.customerEmail,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    DataCell(Text(formatDateTime(o.createdAt))),
                    DataCell(Text('${o.totalQuantity}')),
                    DataCell(Text(formatPrice(o.total))),
                    DataCell(
                      Text(
                        OrderStatuses.paymentStatusLabel(o.paymentStatus),
                      ),
                    ),
                    DataCell(
                      Pill(
                        OrderStatuses.label(o.status),
                        color: OrderStatuses.color(o.status),
                      ),
                    ),
                    DataCell(
                      TextButton(
                        onPressed: () => _open(o),
                        child: const Text('Chi tiết'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilters() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SearchField(
          hint: 'Mã đơn, tên, email, SĐT',
          onChanged: (v) => setState(() => _search = v),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
          ),
          onPressed: _pickRange,
          icon: const Icon(Icons.date_range),
          label: Text(
            _range == null
                ? 'Lọc theo ngày'
                : '${formatDate(_range!.start)} - ${formatDate(_range!.end)}',
          ),
        ),
        if (_range != null)
          TextButton(
            onPressed: () => setState(() => _range = null),
            child: const Text('Xóa lọc ngày'),
          ),
      ],
    );
  }

  Widget _buildRequests() {
    final repo = widget.repo;

    return LiveBuilder<List<AdminOrderRequest>>(
      stream: repo.orderRequests.stream,
      onRetry: repo.orderRequests.restart,
      builder: (context, requests) {
        final query = _search.trim().toLowerCase();

        final filtered = requests.where((r) {
          if (_status != 'all' && r.status != _status) return false;

          if (_range != null && r.createdAt != null) {
            final start = DateTime(
              _range!.start.year,
              _range!.start.month,
              _range!.start.day,
            );
            final end = DateTime(
              _range!.end.year,
              _range!.end.month,
              _range!.end.day,
              23,
              59,
              59,
            );
            if (r.createdAt!.isBefore(start) ||
                r.createdAt!.isAfter(end)) {
              return false;
            }
          }

          if (query.isEmpty) return true;

          final phone = r.address['phoneNumber']?.toString() ?? '';
          return r.id.toLowerCase().contains(query) ||
              r.userId.toLowerCase().contains(query) ||
              r.customerEmail.toLowerCase().contains(query) ||
              phone.contains(query);
        }).toList();

        final pendingCount =
            requests.where((r) => r.isPending).length;
        final approvedCount =
            requests.where((r) => r.isApproved).length;
        final rejectedCount =
            requests.where((r) => r.isRejected).length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text('Tất cả (${requests.length})'),
                  selected: _status == 'all',
                  onSelected: (_) => setState(() => _status = 'all'),
                ),
                ChoiceChip(
                  label: Text('Chờ duyệt ($pendingCount)'),
                  selected: _status == 'pending',
                  onSelected: (_) => setState(() => _status = 'pending'),
                ),
                ChoiceChip(
                  label: Text('Đã duyệt ($approvedCount)'),
                  selected: _status == 'approved',
                  onSelected: (_) => setState(() => _status = 'approved'),
                ),
                ChoiceChip(
                  label: Text('Đã từ chối ($rejectedCount)'),
                  selected: _status == 'rejected',
                  onSelected: (_) => setState(() => _status = 'rejected'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildFilters(),
            const SizedBox(height: 16),
            PagedTable<AdminOrderRequest>(
              items: filtered,
              emptyMessage: 'Không có yêu cầu đặt hàng phù hợp',
              columns: const [
                DataColumn(label: Text('Mã yêu cầu')),
                DataColumn(label: Text('Khách hàng')),
                DataColumn(label: Text('Ngày gửi')),
                DataColumn(label: Text('Số SP'), numeric: true),
                DataColumn(label: Text('Thanh toán')),
                DataColumn(label: Text('Trạng thái')),
                DataColumn(label: Text('')),
              ],
              rowBuilder: (r) {
                final phone =
                    r.address['phoneNumber']?.toString() ?? '';
                final name =
                    r.address['fullName']?.toString() ?? '';
                final statusColor = r.isApproved
                    ? Colors.green
                    : r.isRejected
                        ? Colors.red
                        : Colors.orange;

                return DataRow(
                  onSelectChanged: (_) => _openRequest(r),
                  cells: [
                    DataCell(
                      SizedBox(
                        width: 130,
                        child: Text(
                          r.id,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name.isEmpty ? r.customerEmail : name),
                          Text(
                            phone.isEmpty ? r.customerEmail : phone,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    DataCell(
                      Text(
                        r.createdAt == null
                            ? '—'
                            : formatDateTime(r.createdAt!),
                      ),
                    ),
                    DataCell(Text('${r.items.length}')),
                    DataCell(Text(
                      OrderStatuses.paymentMethodLabel(r.paymentMethod),
                    )),
                    DataCell(
                      Pill(
                        r.isApproved
                            ? 'Đã duyệt'
                            : r.isRejected
                                ? 'Đã từ chối'
                                : 'Chờ xử lý',
                        color: statusColor,
                      ),
                    ),
                    DataCell(
                      TextButton(
                        onPressed: () => _openRequest(r),
                        child: const Text('Chi tiết'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;

    return LiveBuilder<List<AdminOrder>>(
      stream: repo.orders.stream,
      onRetry: repo.orders.restart,
      builder: (context, orders) {
        return LiveBuilder<List<AdminOrderRequest>>(
          stream: repo.orderRequests.stream,
          onRetry: repo.orderRequests.restart,
          builder: (context, requests) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageHeader(
                  title: 'Đơn hàng',
                  subtitle:
                      '${orders.length} đơn chính thức • '
                      '${requests.where((r) => r.isPending).length} yêu cầu chờ duyệt',
                ),
                _buildTabs(orders.length, requests.length),
                if (_showRequests)
                  _buildRequests()
                else
                  _buildOrders(),
              ],
            );
          },
        );
      },
    );
  }
}
