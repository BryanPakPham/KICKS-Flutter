import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/stats.dart';

class DashboardPage extends StatefulWidget {
  final AdminRepo repo;

  const DashboardPage({super.key, required this.repo});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool _monthly = false;

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;

    return LiveBuilder<List<AdminOrder>>(
      stream: repo.orders.stream,
      onRetry: repo.orders.restart,
      builder: (context, orders) {
        return LiveBuilder<List<AdminProduct>>(
          stream: repo.products.stream,
          onRetry: repo.products.restart,
          builder: (context, products) {
            return LiveBuilder<List<AdminUser>>(
              stream: repo.users.stream,
              onRetry: repo.users.restart,
              builder: (context, users) {
                return LiveBuilder<List<AdminVariant>>(
                  stream: repo.variants.stream,
                  onRetry: repo.variants.restart,
                  builder: (context, variants) {
                    return _content(orders, products, users, variants);
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _content(
    List<AdminOrder> orders,
    List<AdminProduct> products,
    List<AdminUser> users,
    List<AdminVariant> variants,
  ) {
    final now = DateTime.now();
    final customers = users.where((u) => !u.isStaff).length;
    final pending = orders.where((o) => o.status == 'pending').length;
    final lowStock = lowStockVariants(variants);
    final activeProducts = products.where((p) => p.isActive).length;

    final series = revenueSeries(
      orders,
      monthly: _monthly,
      from: _monthly
          ? DateTime(now.year, now.month - 11)
          : now.subtract(const Duration(days: 13)),
      to: now,
    );

    final sellers = bestSellers(orders).take(5).toList();

    final productNames = <String, String>{
      for (final p in products) p.id.toString(): p.name,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeader(
          title: 'Tổng quan',
          subtitle: 'Số liệu kinh doanh của cửa hàng KICKS',
        ),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            StatCard(
              title: 'Tổng đơn hàng',
              value: '${orders.length}',
              icon: Icons.receipt_long,
              hint: 'Hiển thị tối đa 1000 đơn mới nhất',
            ),
            StatCard(
              title: 'Doanh thu',
              value: formatPrice(totalRevenue(orders)),
              icon: Icons.payments,
              color: AppColors.success,
              hint: 'Tính trên đơn đã giao',
            ),
            StatCard(
              title: 'Khách hàng',
              value: '$customers',
              icon: Icons.people,
              color: AppColors.info,
            ),
            StatCard(
              title: 'Sản phẩm',
              value: '${products.length}',
              icon: Icons.checkroom,
              hint: '$activeProducts đang kinh doanh',
            ),
            StatCard(
              title: 'Đơn chờ xử lý',
              value: '$pending',
              icon: Icons.hourglass_top,
              color: AppColors.warning,
            ),
            StatCard(
              title: 'Biến thể sắp hết hàng',
              value: '${lowStock.length}',
              icon: Icons.warning_amber,
              color: AppColors.danger,
              hint: 'Tồn kho <= $kLowStockThreshold',
            ),
          ],
        ),
        const SizedBox(height: 24),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _monthly
                          ? 'Doanh thu 12 tháng gần nhất'
                          : 'Doanh thu 14 ngày gần nhất',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Ngày')),
                      ButtonSegment(value: true, label: Text('Tháng')),
                    ],
                    selected: {_monthly},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) =>
                        setState(() => _monthly = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SimpleBarChart(
                points: series
                    .map((p) => BarPoint(p.label, p.revenue))
                    .toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            SizedBox(
              width: 560,
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sản phẩm bán chạy',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (sellers.isEmpty)
                      const EmptyView(message: 'Chưa có đơn hàng nào')
                    else
                      ...sellers.asMap().entries.map((e) {
                        final s = e.value;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: AppColors.ink,
                            foregroundColor: Colors.white,
                            child: Text('${e.key + 1}'),
                          ),
                          title: Text(s.name),
                          subtitle: Text('Đã bán ${s.quantity} đôi'),
                          trailing: Text(
                            formatPrice(s.revenue),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 560,
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sản phẩm sắp hết hàng',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (lowStock.isEmpty)
                      const EmptyView(
                        message: 'Tất cả biến thể còn đủ hàng',
                        icon: Icons.check_circle_outline,
                      )
                    else
                      ...lowStock.take(8).map((v) {
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            productNames[v.productId] ??
                                'Sản phẩm #${v.productId}',
                          ),
                          subtitle: Text('${v.color} • Size ${v.size}'),
                          trailing: Pill(
                            v.stock <= 0 ? 'Hết hàng' : 'Còn ${v.stock}',
                            color: v.stock <= 0
                                ? AppColors.danger
                                : AppColors.warning,
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
