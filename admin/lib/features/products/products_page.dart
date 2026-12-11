import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/category_label.dart';
import '../../core/functions_api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import 'product_form.dart';
import 'product_preview.dart';

class ProductsPage extends StatefulWidget {
  final AdminRepo repo;

  const ProductsPage({super.key, required this.repo});

  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  String _search = '';
  String _status = 'all'; // all | active | hidden
  String _category = 'all';

  Future<void> _openForm({
    AdminProduct? product,
    required List<String> categories,
    required List<AdminVariant> variants,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ProductFormDialog(
        product: product,
        categories: categories,
        variants: variants
            .where((v) => product != null && v.productId == '${product.id}')
            .toList(),
      ),
    );

    if (saved == true && mounted) {
      showSnack(
        context,
        product == null ? 'Đã thêm sản phẩm' : 'Đã lưu thay đổi sản phẩm',
      );
    }
  }

  // Ẩn / hiện sản phẩm (ngừng kinh doanh) qua Cloud Function
  Future<void> _toggleActive(AdminProduct p) async {
    final hide = p.isActive;

    final ok = await confirmDialog(
      context,
      title: hide ? 'Ngừng kinh doanh' : 'Kinh doanh lại',
      message: hide
          ? 'Sản phẩm "${p.name}" sẽ bị ẩn khỏi ứng dụng khách hàng. '
              'Dữ liệu và đơn hàng cũ vẫn được giữ nguyên.'
          : 'Sản phẩm "${p.name}" sẽ hiển thị lại trên ứng dụng khách hàng.',
      confirmText: hide ? 'Ẩn sản phẩm' : 'Hiển thị',
      danger: hide,
    );
    if (!ok || !mounted) return;

    try {
      await AdminApi.call('upsertProduct', {
        'id': p.id,
        'name': p.name,
        'productCode': p.code,
        'brand': p.brand,
        'price': p.price.round(),
        'description': p.description,
        'categories': p.categories,
        'slug': p.slug,
        'isActive': !p.isActive,
        'colors': p.colors
            .map(
              (c) => {
                'name': c.name,
                'sideImage': c.sideImage,
                'topImage': c.topImage,
                'sizes': c.sizes,
              },
            )
            .toList(),
      });
      if (!mounted) return;
      showSnack(context, hide ? 'Đã ẩn sản phẩm' : 'Đã hiển thị sản phẩm');
    } on AdminException catch (e) {
      if (!mounted) return;
      showSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;

    return LiveBuilder<List<AdminProduct>>(
      stream: repo.products.stream,
      onRetry: repo.products.restart,
      builder: (context, products) {
        return LiveBuilder<List<AdminVariant>>(
          stream: repo.variants.stream,
          onRetry: repo.variants.restart,
          builder: (context, variants) {
            return LiveBuilder<List<CategoryItem>>(
              stream: repo.categories.stream,
              onRetry: repo.categories.restart,
              builder: (context, cats) {
                return _content(products, variants, cats);
              },
            );
          },
        );
      },
    );
  }

  Widget _content(
    List<AdminProduct> products,
    List<AdminVariant> variants,
    List<CategoryItem> cats,
  ) {
    final categoryNames = cats.map((c) => c.name).toList();

    // Tổng tồn kho theo sản phẩm
    final stockByProduct = <String, int>{};
    for (final v in variants) {
      stockByProduct[v.productId] = (stockByProduct[v.productId] ?? 0) + v.stock;
    }

    final query = _search.trim().toLowerCase();
    final filtered = products.where((p) {
      if (_status == 'active' && !p.isActive) return false;
      if (_status == 'hidden' && p.isActive) return false;
      if (_category != 'all' && !p.categories.contains(_category)) {
        return false;
      }
      if (query.isEmpty) return true;
      return p.name.toLowerCase().contains(query) ||
          p.code.toLowerCase().contains(query) ||
          p.brand.toLowerCase().contains(query);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Sản phẩm',
          subtitle: '${products.length} sản phẩm',
          actions: [
            FilledButton.icon(
              style: primaryButton(),
              onPressed: () => _openForm(
                categories: categoryNames,
                variants: variants,
              ),
              icon: const Icon(Icons.add),
              label: const Text('Thêm sản phẩm'),
            ),
          ],
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SearchField(
              hint: 'Tìm theo tên, mã, thương hiệu',
              onChanged: (v) => setState(() => _search = v),
            ),
            DropdownField<String>(
              label: 'Trạng thái',
              value: _status,
              items: const [
                DropdownMenuItem(value: 'all', child: Text('Tất cả')),
                DropdownMenuItem(value: 'active', child: Text('Đang bán')),
                DropdownMenuItem(value: 'hidden', child: Text('Đã ẩn')),
              ],
              onChanged: (v) => setState(() => _status = v),
            ),
            DropdownField<String>(
              label: 'Danh mục',
              value: categoryNames.contains(_category) ? _category : 'all',
              items: [
                const DropdownMenuItem(value: 'all', child: Text('Tất cả')),
                ...categoryNames.map(
                  (c) => DropdownMenuItem(value: c, child: Text(categoryLabel(c))),
                ),
              ],
              onChanged: (v) => setState(() => _category = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        PagedTable<AdminProduct>(
          items: filtered,
          emptyMessage: 'Không có sản phẩm phù hợp',
          columns: const [
            DataColumn(label: Text('Sản phẩm')),
            DataColumn(label: Text('Thương hiệu')),
            DataColumn(label: Text('Giá'), numeric: true),
            DataColumn(label: Text('Danh mục')),
            DataColumn(label: Text('Tồn kho'), numeric: true),
            DataColumn(label: Text('Trạng thái')),
            DataColumn(label: Text('Thao tác')),
          ],
          rowBuilder: (p) {
            final stock = stockByProduct['${p.id}'];

            return DataRow(
              cells: [
                DataCell(
                  Row(
                    children: [
                      ProductThumb(p.thumbnail),
                      const SizedBox(width: 12),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text(
                              p.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            p.code,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                DataCell(Text(p.brand.isEmpty ? '-' : p.brand)),
                DataCell(Text(formatPrice(p.price))),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: Text(
                      p.categories.where((c) => c != 'All Shoes').map(categoryLabel).join(', '),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    stock == null ? '-' : '$stock',
                    style: TextStyle(
                      color: (stock != null && stock <= 0)
                          ? AppColors.danger
                          : null,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                DataCell(
                  p.isActive
                      ? const Pill('Đang bán', color: AppColors.success)
                      : const Pill('Đã ẩn', color: AppColors.muted),
                ),
                DataCell(
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Xem trước',
                        onPressed: () => showProductPreview(
                          context,
                          name: p.name,
                          brand: p.brand,
                          price: p.price,
                          description: p.description,
                          categories: p.categories,
                          colors: p.colors,
                          isActive: p.isActive,
                        ),
                        icon: const Icon(Icons.visibility_outlined),
                      ),
                      IconButton(
                        tooltip: 'Sửa',
                        onPressed: () => _openForm(
                          product: p,
                          categories: categoryNames,
                          variants: variants,
                        ),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: p.isActive ? 'Ngừng kinh doanh' : 'Kinh doanh lại',
                        onPressed: () => _toggleActive(p),
                        icon: Icon(
                          p.isActive
                              ? Icons.visibility_off_outlined
                              : Icons.visibility,
                          color: p.isActive ? AppColors.danger : AppColors.success,
                        ),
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
