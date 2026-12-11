import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/stats.dart';

class ReportsPage extends StatefulWidget {
  final AdminRepo repo;

  const ReportsPage({super.key, required this.repo});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late DateTimeRange _range;
  bool _monthly = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _range = DateTimeRange(
      start: DateTime(now.year, now.month, now.day)
          .subtract(const Duration(days: 29)),
      end: DateTime(now.year, now.month, now.day),
    );
  }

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

  void _preset(int days) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _range = DateTimeRange(
        start: today.subtract(Duration(days: days - 1)),
        end: today,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;

    return LiveBuilder<List<AdminOrder>>(
      stream: repo.orders.stream,
      onRetry: repo.orders.restart,
      builder: (context, orders) {
        return LiveBuilder<List<AdminVariant>>(
          stream: repo.variants.stream,
          onRetry: repo.variants.restart,
          builder: (context, variants) {
            return LiveBuilder<List<AdminProduct>>(
              stream: repo.products.stream,
              onRetry: repo.products.restart,
              builder: (context, products) {
                return _content(orders, variants, products);
              },
            );
          },
        );
      },
    );
  }

  Widget _content(
    List<AdminOrder> allOrders,
    List<AdminVariant> variants,
    List<AdminProduct> products,
  ) {
    final start = DateTime(
      _range.start.year,
      _range.start.month,
      _range.start.day,
    );
    final end = DateTime(
      _range.end.year,
      _range.end.month,
      _range.end.day,
      23,
      59,
      59,
    );

    final orders = allOrders
        .where((o) => !o.createdAt.isBefore(start) && !o.createdAt.isAfter(end))
        .toList();

    final delivered = orders.where((o) => o.status == 'delivered').length;
    final cancelled = orders.where((o) => o.status == 'cancelled').length;
    final inProgress = orders.length - delivered - cancelled;
    final revenue = totalRevenue(orders);
    final cancelRate =
        orders.isEmpty ? 0.0 : cancelled * 100 / orders.length;
    final avg = delivered == 0 ? 0.0 : revenue / delivered;

    final series = revenueSeries(
      orders,
      monthly: _monthly,
      from: start,
      to: end,
    );

    final sellers = bestSellers(orders).take(10).toList();

    // ---- Tồn kho ----
    final priceById = <String, double>{
      for (final p in products) '${p.id}': p.price,
    };
    final nameById = <String, String>{
      for (final p in products) '${p.id}': p.name,
    };
    final totalUnits = variants.fold<int>(0, (s, v) => s + v.stock);
    final stockValue = variants.fold<double>(
      0,
      (s, v) => s + v.stock * (priceById[v.productId] ?? 0),
    );
    final outOfStock = variants.where((v) => v.stock <= 0).length;
    final low = variants
        .where((v) => v.stock > 0 && v.stock <= kLowStockThreshold)
        .length;

    final stockByProduct = <String, int>{};
    for (final v in variants) {
      stockByProduct[v.productId] =
          (stockByProduct[v.productId] ?? 0) + v.stock;
    }
    final stockRows = stockByProduct.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Báo cáo & thống kê',
          subtitle: '${formatDate(_range.start)} - ${formatDate(_range.end)}',
          actions: [
            OutlinedButton(
              onPressed: () => _preset(7),
              child: const Text('7 ngày'),
            ),
            OutlinedButton(
              onPressed: () => _preset(30),
              child: const Text('30 ngày'),
            ),
            OutlinedButton(
              onPressed: () => _preset(90),
              child: const Text('90 ngày'),
            ),
            FilledButton.icon(
              style: primaryButton(),
              onPressed: _pickRange,
              icon: const Icon(Icons.date_range),
              label: const Text('Chọn khoảng ngày'),
            ),
          ],
        ),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            StatCard(
              title: 'Tổng doanh thu',
              value: formatPrice(revenue),
              icon: Icons.payments,
              color: AppColors.success,
              hint: 'Đơn đã giao',
            ),
            StatCard(
              title: 'Tổng số đơn',
              value: '${orders.length}',
              icon: Icons.receipt_long,
            ),
            StatCard(
              title: 'Đơn thành công',
              value: '$delivered',
              icon: Icons.check_circle,
              color: AppColors.info,
              hint: 'Giá trị TB ${formatPrice(avg)}',
            ),
            StatCard(
              title: 'Đơn bị hủy',
              value: '$cancelled',
              icon: Icons.cancel,
              color: AppColors.danger,
              hint: 'Tỷ lệ hủy ${cancelRate.toStringAsFixed(1)}%',
            ),
            StatCard(
              title: 'Đang xử lý',
              value: '$inProgress',
              icon: Icons.local_shipping,
              color: AppColors.warning,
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
                  const Expanded(
                    child: Text(
                      'Doanh thu theo thời gian',
                      style: TextStyle(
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
                points:
                    series.map((p) => BarPoint(p.label, p.revenue)).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Sản phẩm bán chạy',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        PagedTable<BestSeller>(
          items: sellers,
          emptyMessage: 'Chưa có đơn hàng trong khoảng thời gian này',
          columns: const [
            DataColumn(label: Text('#')),
            DataColumn(label: Text('Sản phẩm')),
            DataColumn(label: Text('Đã bán'), numeric: true),
            DataColumn(label: Text('Doanh thu'), numeric: true),
          ],
          rowBuilder: (s) {
            return DataRow(
              cells: [
                DataCell(Text('${sellers.indexOf(s) + 1}')),
                DataCell(Text(s.name)),
                DataCell(Text('${s.quantity}')),
                DataCell(Text(formatPrice(s.revenue))),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        const Text(
          'Thống kê tồn kho (hiện tại)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            StatCard(
              title: 'Tổng tồn kho',
              value: '$totalUnits',
              icon: Icons.inventory_2,
              hint: 'đôi giày',
            ),
            StatCard(
              title: 'Giá trị tồn kho',
              value: formatPrice(stockValue),
              icon: Icons.account_balance_wallet,
              color: AppColors.info,
              hint: 'Theo giá bán',
            ),
            StatCard(
              title: 'Sắp hết hàng',
              value: '$low',
              icon: Icons.warning_amber,
              color: AppColors.warning,
            ),
            StatCard(
              title: 'Đã hết hàng',
              value: '$outOfStock',
              icon: Icons.remove_shopping_cart,
              color: AppColors.danger,
            ),
          ],
        ),
        const SizedBox(height: 16),
        PagedTable<MapEntry<String, int>>(
          items: stockRows,
          pageSize: 8,
          emptyMessage: 'Chưa có dữ liệu tồn kho',
          columns: const [
            DataColumn(label: Text('Sản phẩm')),
            DataColumn(label: Text('Tổng tồn kho'), numeric: true),
          ],
          rowBuilder: (e) {
            return DataRow(
              cells: [
                DataCell(Text(nameById[e.key] ?? 'Sản phẩm #${e.key}')),
                DataCell(
                  Text(
                    '${e.value}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: e.value <= 0 ? AppColors.danger : null,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
