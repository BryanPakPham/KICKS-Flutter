import 'package:flutter/material.dart';

import '../../core/functions_api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/stats.dart';

class InventoryPage extends StatefulWidget {
  final AdminRepo repo;

  const InventoryPage({super.key, required this.repo});

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  String _search = '';
  String _filter = 'all'; // all | low | out
  final Set<String> _busy = {};

  Future<void> _call(
    String busyKey,
    int productId,
    Map<String, dynamic> variant,
  ) async {
    if (_busy.contains(busyKey)) return;
    setState(() => _busy.add(busyKey));

    try {
      await AdminApi.call('updateInventory', {
        'productId': productId,
        'variants': [variant],
      });
      if (!mounted) return;
      showSnack(context, 'Đã cập nhật tồn kho');
    } on AdminException catch (e) {
      if (!mounted) return;
      showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(busyKey));
    }
  }

  // Đặt tồn kho = một con số cụ thể
  Future<void> _setStock(AdminVariant v) async {
    final controller = TextEditingController(text: '${v.stock}');

    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Tồn kho ${v.color} / size ${v.size}'),
        content: SizedBox(
          width: 320,
          child: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: inputDec('Số lượng tồn kho mới'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy bỏ'),
          ),
          FilledButton(
            style: primaryButton(),
            onPressed: () {
              final n = int.tryParse(controller.text.trim());
              if (n == null || n < 0) return;
              Navigator.pop(dialogContext, n);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (value == null || value == v.stock) return;

    await _call(v.id + v.productId, int.parse(v.productId), {
      'color': v.color,
      'size': v.size,
      'stock': value,
    });
  }

  // Nhập thêm / xuất bớt (cộng trừ an toàn khi đang có đơn hàng)
  Future<void> _adjust(AdminVariant v, int delta) async {
    await _call(v.id + v.productId, int.parse(v.productId), {
      'color': v.color,
      'size': v.size,
      'delta': delta,
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;

    return LiveBuilder<List<AdminVariant>>(
      stream: repo.variants.stream,
      onRetry: repo.variants.restart,
      builder: (context, variants) {
        return LiveBuilder<List<AdminProduct>>(
          stream: repo.products.stream,
          onRetry: repo.products.restart,
          builder: (context, products) {
            return _content(variants, products);
          },
        );
      },
    );
  }

  Widget _content(List<AdminVariant> variants, List<AdminProduct> products) {
    final byId = <String, AdminProduct>{
      for (final p in products) '${p.id}': p,
    };

    final low = lowStockVariants(variants);
    final outCount = variants.where((v) => v.stock <= 0).length;
    final totalUnits = variants.fold<int>(0, (s, v) => s + v.stock);

    final query = _search.trim().toLowerCase();
    final filtered = variants.where((v) {
      if (_filter == 'low' && !(v.stock > 0 && v.stock <= kLowStockThreshold)) {
        return false;
      }
      if (_filter == 'out' && v.stock > 0) return false;

      if (query.isEmpty) return true;
      final p = byId[v.productId];
      return (p?.name.toLowerCase().contains(query) ?? false) ||
          (p?.code.toLowerCase().contains(query) ?? false) ||
          v.sku.toLowerCase().contains(query) ||
          v.color.toLowerCase().contains(query);
    }).toList();

    // Hết hàng / sắp hết lên đầu, sau đó theo tên sản phẩm
    filtered.sort((a, b) {
      final c = a.stock.compareTo(b.stock);
      if (c != 0) return c;
      return (byId[a.productId]?.name ?? '')
          .compareTo(byId[b.productId]?.name ?? '');
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeader(
          title: 'Quản lý tồn kho',
          subtitle: 'Mỗi màu và size có số lượng tồn kho riêng',
        ),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            StatCard(
              title: 'Tổng số biến thể',
              value: '${variants.length}',
              icon: Icons.view_list_outlined,
            ),
            StatCard(
              title: 'Tổng tồn kho',
              value: '$totalUnits',
              icon: Icons.inventory_2,
              color: AppColors.info,
              hint: 'đôi giày',
            ),
            StatCard(
              title: 'Sắp hết hàng',
              value: '${low.length - outCount}',
              icon: Icons.warning_amber,
              color: AppColors.warning,
              hint: 'Còn 1 - $kLowStockThreshold',
            ),
            StatCard(
              title: 'Đã hết hàng',
              value: '$outCount',
              icon: Icons.remove_shopping_cart,
              color: AppColors.danger,
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (low.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Cảnh báo: có ${low.length} biến thể sắp hết hoặc đã hết hàng. '
              'Hãy nhập thêm hàng.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SearchField(
              hint: 'Tìm theo tên, mã, SKU, màu',
              onChanged: (v) => setState(() => _search = v),
            ),
            DropdownField<String>(
              label: 'Lọc',
              value: _filter,
              items: const [
                DropdownMenuItem(value: 'all', child: Text('Tất cả')),
                DropdownMenuItem(value: 'low', child: Text('Sắp hết hàng')),
                DropdownMenuItem(value: 'out', child: Text('Đã hết hàng')),
              ],
              onChanged: (v) => setState(() => _filter = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        PagedTable<AdminVariant>(
          items: filtered,
          pageSize: 12,
          emptyMessage: 'Chưa có dữ liệu tồn kho. Hãy chạy script seed hoặc thêm sản phẩm.',
          columns: const [
            DataColumn(label: Text('Sản phẩm')),
            DataColumn(label: Text('Màu')),
            DataColumn(label: Text('Size')),
            DataColumn(label: Text('SKU')),
            DataColumn(label: Text('Tồn kho'), numeric: true),
            DataColumn(label: Text('Điều chỉnh')),
          ],
          rowBuilder: (v) {
            final p = byId[v.productId];
            final busy = _busy.contains(v.id + v.productId);

            Color? color;
            if (v.stock <= 0) {
              color = AppColors.danger;
            } else if (v.stock <= kLowStockThreshold) {
              color = AppColors.warning;
            }

            return DataRow(
              cells: [
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: Text(
                      p?.name ?? 'Sản phẩm #${v.productId}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                DataCell(Text(v.color)),
                DataCell(Text(v.size)),
                DataCell(
                  Text(
                    v.sku,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    v.stock <= 0 ? 'Hết hàng' : '${v.stock}',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                DataCell(
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Giảm 1',
                        onPressed: busy || v.stock <= 0
                            ? null
                            : () => _adjust(v, -1),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      IconButton(
                        tooltip: 'Tăng 1',
                        onPressed: busy ? null : () => _adjust(v, 1),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => _adjust(v, 10),
                        child: const Text('+10'),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => _setStock(v),
                        child: const Text('Đặt số lượng'),
                      ),
                    ],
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
