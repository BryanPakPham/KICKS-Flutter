import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';

// Quản lý khách hàng. Admin chỉ xem thông tin cơ bản và lịch sử mua hàng.
// Địa chỉ, giỏ hàng, wishlist KHÔNG được mở cho Admin (theo Security Rules).
class CustomersPage extends StatefulWidget {
  final AdminRepo repo;

  const CustomersPage({super.key, required this.repo});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  String _search = '';

  void _open(AdminUser user, List<AdminOrder> orders) {
    final mine = orders.where((o) => o.ownerUid == user.uid).toList();
    final spent = mine
        .where((o) => o.status == 'delivered')
        .fold<double>(0, (s, o) => s + o.total);

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(user.fullName.isEmpty ? user.email : user.fullName),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Email: ${user.email}'),
                Text(
                  'Số điện thoại: '
                  '${user.phoneNumber.isEmpty ? '-' : user.phoneNumber}',
                ),
                Text(
                  'Tham gia: '
                  '${user.createdAt == null ? '-' : formatDate(user.createdAt!)}',
                ),
                const SizedBox(height: 8),
                Text(
                  'Tổng chi tiêu (đơn đã giao): ${formatPrice(spent)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                Text(
                  'Lịch sử mua hàng (${mine.length} đơn)',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (mine.isEmpty)
                  const Text(
                    'Chưa có đơn hàng',
                    style: TextStyle(color: AppColors.muted),
                  )
                else
                  ...mine.map(
                    (o) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text('#${o.code} • ${formatPrice(o.total)}'),
                      subtitle: Text(formatDateTime(o.createdAt)),
                      trailing: Pill(
                        OrderStatuses.label(o.status),
                        color: OrderStatuses.color(o.status),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;

    return LiveBuilder<List<AdminUser>>(
      stream: repo.users.stream,
      onRetry: repo.users.restart,
      builder: (context, users) {
        return LiveBuilder<List<AdminOrder>>(
          stream: repo.orders.stream,
          onRetry: repo.orders.restart,
          builder: (context, orders) {
            final customers = users.where((u) => !u.isStaff).toList();
            final query = _search.trim().toLowerCase();

            final filtered = customers.where((u) {
              if (query.isEmpty) return true;
              return u.fullName.toLowerCase().contains(query) ||
                  u.email.toLowerCase().contains(query) ||
                  u.phoneNumber.contains(query);
            }).toList();

            final orderCount = <String, int>{};
            for (final o in orders) {
              orderCount[o.ownerUid] = (orderCount[o.ownerUid] ?? 0) + 1;
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageHeader(
                  title: 'Khách hàng',
                  subtitle: '${customers.length} khách hàng',
                ),
                SearchField(
                  hint: 'Tìm theo tên, email, SĐT',
                  onChanged: (v) => setState(() => _search = v),
                ),
                const SizedBox(height: 16),
                PagedTable<AdminUser>(
                  items: filtered,
                  emptyMessage: 'Chưa có khách hàng nào',
                  columns: const [
                    DataColumn(label: Text('Họ tên')),
                    DataColumn(label: Text('Email')),
                    DataColumn(label: Text('Số điện thoại')),
                    DataColumn(label: Text('Tham gia')),
                    DataColumn(label: Text('Số đơn'), numeric: true),
                    DataColumn(label: Text('')),
                  ],
                  rowBuilder: (u) {
                    return DataRow(
                      onSelectChanged: (_) => _open(u, orders),
                      cells: [
                        DataCell(Text(u.fullName.isEmpty ? '-' : u.fullName)),
                        DataCell(Text(u.email)),
                        DataCell(
                          Text(u.phoneNumber.isEmpty ? '-' : u.phoneNumber),
                        ),
                        DataCell(
                          Text(
                            u.createdAt == null ? '-' : formatDate(u.createdAt!),
                          ),
                        ),
                        DataCell(Text('${orderCount[u.uid] ?? 0}')),
                        DataCell(
                          TextButton(
                            onPressed: () => _open(u, orders),
                            child: const Text('Xem'),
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
      },
    );
  }
}
