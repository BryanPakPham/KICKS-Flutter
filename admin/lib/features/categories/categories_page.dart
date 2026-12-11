import 'package:flutter/material.dart';

import '../../core/functions_api.dart';
import '../../core/category_label.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repo.dart';

class CategoriesPage extends StatelessWidget {
  final AdminRepo repo;

  const CategoriesPage({super.key, required this.repo});

  Future<void> _edit(
    BuildContext context, {
    CategoryItem? item,
  }) async {
    final name = await promptDialog(
      context,
      title: item == null ? 'Thêm danh mục' : 'Đổi tên danh mục',
      label: 'Tên danh mục bằng tiếng Việt',
      initialValue: item == null ? '' : categoryLabel(item.name),
    );
    if (name == null || !context.mounted) return;
    // Tránh đổi mã danh mục trong Firestore khi chỉ xác nhận tên hiển thị.
    if (item != null && name.trim() == categoryLabel(item.name)) return;

    try {
      await AdminApi.call('upsertCategory', {
        'name': name,
        'oldName': item?.name ?? '',
        'sortOrder': item?.sortOrder ?? 100,
      });
      if (!context.mounted) return;
      showSnack(context, item == null ? 'Đã thêm danh mục' : 'Đã đổi tên danh mục');
    } on AdminException catch (e) {
      if (!context.mounted) return;
      showSnack(context, e.message, error: true);
    }
  }

  Future<void> _delete(BuildContext context, CategoryItem item) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa danh mục',
      message: 'Xóa danh mục "${categoryLabel(item.name)}"? '
          'Chỉ xóa được khi không còn sản phẩm nào dùng danh mục này.',
      confirmText: 'Xóa',
      danger: true,
    );
    if (!ok || !context.mounted) return;

    try {
      await AdminApi.call('deleteCategory', {'name': item.name});
      if (!context.mounted) return;
      showSnack(context, 'Đã xóa danh mục');
    } on AdminException catch (e) {
      if (!context.mounted) return;
      showSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LiveBuilder<List<CategoryItem>>(
      stream: repo.categories.stream,
      onRetry: repo.categories.restart,
      builder: (context, categories) {
        return LiveBuilder<List<AdminProduct>>(
          stream: repo.products.stream,
          onRetry: repo.products.restart,
          builder: (context, products) {
            final counts = <String, int>{};
            for (final p in products) {
              for (final c in p.categories) {
                counts[c] = (counts[c] ?? 0) + 1;
              }
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageHeader(
                  title: 'Danh mục',
                  subtitle: '${categories.length} danh mục',
                  actions: [
                    FilledButton.icon(
                      style: primaryButton(),
                      onPressed: () => _edit(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Thêm danh mục'),
                    ),
                  ],
                ),
                PagedTable<CategoryItem>(
                  items: categories,
                  emptyMessage:
                      'Chưa có danh mục. Hãy chạy script seed để tạo danh mục mặc định.',
                  columns: const [
                    DataColumn(label: Text('Tên danh mục')),
                    DataColumn(label: Text('Số sản phẩm'), numeric: true),
                    DataColumn(label: Text('Thao tác')),
                  ],
                  rowBuilder: (c) {
                    final locked = c.name == 'All Shoes';

                    return DataRow(
                      cells: [
                        DataCell(
                          Row(
                            children: [
                              Text(
                                categoryLabel(c.name),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (locked) ...[
                                const SizedBox(width: 8),
                                const Pill('Mặc định', color: AppColors.muted),
                              ],
                            ],
                          ),
                        ),
                        DataCell(Text('${counts[c.name] ?? 0}')),
                        DataCell(
                          locked
                              ? const SizedBox.shrink()
                              : Row(
                                  children: [
                                    IconButton(
                                      tooltip: 'Đổi tên',
                                      onPressed: () => _edit(context, item: c),
                                      icon: const Icon(Icons.edit_outlined),
                                    ),
                                    IconButton(
                                      tooltip: 'Xóa',
                                      onPressed: () => _delete(context, c),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: AppColors.danger,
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
          },
        );
      },
    );
  }
}
