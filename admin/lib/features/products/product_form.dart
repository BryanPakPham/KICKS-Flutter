import 'package:flutter/material.dart';

import '../../core/functions_api.dart';
import '../../core/category_label.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import 'product_preview.dart';

// Khóa biến thể: phải khớp functions/src/logic.ts và app Customer
String variantKeyOf(String color, String size) {
  return '${color}_$size'.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '-');
}

// Dữ liệu nháp của một màu trong form
class _ColorDraft {
  final TextEditingController name;
  final TextEditingController side;
  final TextEditingController top;
  final TextEditingController sizes;

  // Tồn kho theo size. Để trống = giữ nguyên (sản phẩm cũ) hoặc 0 (mới)
  final Map<String, TextEditingController> stock = {};

  _ColorDraft({
    String nameText = '',
    String sideText = '',
    String topText = '',
    String sizesText = '',
  })  : name = TextEditingController(text: nameText),
        side = TextEditingController(text: sideText),
        top = TextEditingController(text: topText),
        sizes = TextEditingController(text: sizesText);

  List<String> get sizeList {
    final seen = <String>{};
    final result = <String>[];
    for (final part in sizes.text.split(',')) {
      final s = part.trim();
      if (s.isNotEmpty && seen.add(s)) result.add(s);
    }
    return result;
  }

  // Tạo / xóa ô nhập tồn kho cho khớp danh sách size hiện tại
  void syncStock() {
    final current = sizeList;

    for (final size in current) {
      stock.putIfAbsent(size, () => TextEditingController());
    }

    final removed = stock.keys.where((s) => !current.contains(s)).toList();
    for (final size in removed) {
      stock.remove(size)?.dispose();
    }
  }

  void dispose() {
    name.dispose();
    side.dispose();
    top.dispose();
    sizes.dispose();
    for (final c in stock.values) {
      c.dispose();
    }
  }
}

class ProductFormDialog extends StatefulWidget {
  // null = thêm mới
  final AdminProduct? product;
  final List<String> categories;
  final List<AdminVariant> variants; // biến thể hiện có của sản phẩm này

  const ProductFormDialog({
    super.key,
    required this.product,
    required this.categories,
    required this.variants,
  });

  @override
  State<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<ProductFormDialog> {
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _brand;
  late final TextEditingController _price;
  late final TextEditingController _description;

  final Set<String> _selectedCategories = {};
  final List<_ColorDraft> _colors = [];
  bool _isActive = true;

  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();

    final p = widget.product;

    _name = TextEditingController(text: p?.name ?? '');
    _code = TextEditingController(text: p?.code ?? '');
    _brand = TextEditingController(text: p?.brand ?? '');
    _price = TextEditingController(
      text: p == null ? '' : p.price.round().toString(),
    );
    _description = TextEditingController(text: p?.description ?? '');
    _isActive = p?.isActive ?? true;

    if (p != null) {
      _selectedCategories.addAll(p.categories);

      for (final c in p.colors) {
        final draft = _ColorDraft(
          nameText: c.name,
          sideText: c.sideImage,
          topText: c.topImage,
          sizesText: c.sizes.join(', '),
        );
        draft.syncStock();

        // Điền tồn kho hiện tại
        for (final size in c.sizes) {
          final key = variantKeyOf(c.name, size);
          for (final v in widget.variants) {
            if (v.id == key) {
              draft.stock[size]?.text = v.stock.toString();
            }
          }
        }
        _colors.add(draft);
      }
    }

    if (_colors.isEmpty) _colors.add(_ColorDraft());
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _brand.dispose();
    _price.dispose();
    _description.dispose();
    for (final c in _colors) {
      c.dispose();
    }
    super.dispose();
  }

  List<AdminColor> _draftColors() {
    return _colors
        .map(
          (c) => AdminColor(
            name: c.name.text.trim(),
            sideImage: c.side.text.trim(),
            topImage: c.top.text.trim(),
            sizes: c.sizeList,
          ),
        )
        .toList();
  }

  void _preview() {
    showProductPreview(
      context,
      name: _name.text.trim(),
      brand: _brand.text.trim(),
      price: double.tryParse(_price.text.trim()) ?? 0,
      description: _description.text.trim(),
      categories: _selectedCategories.toList(),
      colors: _draftColors(),
      isActive: _isActive,
    );
  }

  // Kiểm tra dữ liệu và tạo payload gửi Cloud Function.
  // Trả về null nếu có lỗi (đã set _error).
  Map<String, dynamic>? _buildPayload() {
    final name = _name.text.trim();
    final code = _code.text.trim();
    final price = int.tryParse(_price.text.trim());

    if (name.isEmpty) return _fail('Vui lòng nhập tên sản phẩm');
    if (!RegExp(r'^[A-Za-z0-9._-]{2,40}$').hasMatch(code)) {
      return _fail('Mã sản phẩm chỉ gồm chữ, số, dấu . _ - (2-40 ký tự)');
    }
    if (price == null || price < 0) {
      return _fail('Giá phải là số nguyên không âm (VND)');
    }
    if (_colors.isEmpty) return _fail('Cần ít nhất một màu');

    final names = <String>{};
    final colors = <Map<String, dynamic>>[];

    for (var i = 0; i < _colors.length; i++) {
      final c = _colors[i];
      final colorName = c.name.text.trim();
      final label = 'Màu #${i + 1}';

      if (colorName.isEmpty) return _fail('$label: vui lòng nhập tên màu');
      if (!names.add(colorName.toLowerCase())) {
        return _fail('Màu "$colorName" bị trùng');
      }
      if (c.side.text.trim().isEmpty) {
        return _fail('$label: vui lòng nhập ảnh nghiêng (URL hoặc đường dẫn)');
      }
      if (c.sizeList.isEmpty) {
        return _fail('$label: vui lòng nhập ít nhất một size');
      }

      final stock = <String, int>{};
      for (final size in c.sizeList) {
        final text = c.stock[size]?.text.trim() ?? '';
        if (text.isEmpty) continue;
        final qty = int.tryParse(text);
        if (qty == null || qty < 0) {
          return _fail('$label, size $size: tồn kho phải là số nguyên >= 0');
        }
        stock[size] = qty;
      }

      colors.add({
        'name': colorName,
        'sideImage': c.side.text.trim(),
        'topImage': c.top.text.trim(),
        'sizes': c.sizeList,
        'stock': stock,
      });
    }

    return {
      if (_isEdit) 'id': widget.product!.id,
      'name': name,
      'productCode': code,
      'brand': _brand.text.trim(),
      'price': price,
      'description': _description.text.trim(),
      'categories': _selectedCategories.toList(),
      'colors': colors,
      'isActive': _isActive,
      if (_isEdit) 'slug': widget.product!.slug,
    };
  }

  Map<String, dynamic>? _fail(String message) {
    setState(() => _error = message);
    return null;
  }

  Future<void> _save() async {
    setState(() => _error = null);

    final payload = _buildPayload();
    if (payload == null) return;

    setState(() => _saving = true);

    try {
      await AdminApi.call('upsertProduct', payload);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on AdminException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Không thể lưu sản phẩm. Vui lòng thử lại.';
      });
    }
  }

  Widget _colorCard(int index) {
    final c = _colors[index];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Màu #${index + 1}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              if (_colors.length > 1)
                IconButton(
                  tooltip: 'Xóa màu này',
                  onPressed: () {
                    setState(() {
                      final removed = _colors.removeAt(index);
                      removed.dispose();
                    });
                  },
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                  ),
                ),
            ],
          ),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 200,
                child: TextField(
                  controller: c.name,
                  onChanged: (_) => setState(() {}),
                  decoration: inputDec('Tên màu', hint: 'Black'),
                ),
              ),
              SizedBox(
                width: 380,
                child: TextField(
                  controller: c.side,
                  decoration: inputDec(
                    'Ảnh nghiêng (URL hoặc assets/...)',
                  ),
                ),
              ),
              SizedBox(
                width: 380,
                child: TextField(
                  controller: c.top,
                  decoration: inputDec('Ảnh nhìn từ trên (tùy chọn)'),
                ),
              ),
              SizedBox(
                width: 380,
                child: TextField(
                  controller: c.sizes,
                  onChanged: (_) => setState(c.syncStock),
                  decoration: inputDec(
                    'Danh sách size, cách nhau bằng dấu phẩy',
                    hint: '39, 40, 41, 42',
                  ),
                ),
              ),
            ],
          ),
          if (c.sizeList.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _isEdit
                  ? 'Tồn kho theo size (để trống = giữ nguyên hiện tại)'
                  : 'Tồn kho ban đầu theo size (để trống = 0)',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: c.sizeList.map((size) {
                final ctrl = c.stock[size];

                return SizedBox(
                  width: 100,
                  child: TextField(
                    controller: ctrl,
                    keyboardType: TextInputType.number,
                    decoration: inputDec('Size $size'),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 820),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEdit ? 'SỬA SẢN PHẨM' : 'THÊM SẢN PHẨM',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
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
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: 420,
                          child: TextField(
                            controller: _name,
                            decoration: inputDec('Tên sản phẩm'),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: TextField(
                            controller: _code,
                            decoration: inputDec('Mã sản phẩm'),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: TextField(
                            controller: _brand,
                            decoration: inputDec('Thương hiệu'),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: TextField(
                            controller: _price,
                            keyboardType: TextInputType.number,
                            decoration: inputDec('Giá (VND)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _description,
                      maxLines: 4,
                      decoration: inputDec('Mô tả'),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Danh mục',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: widget.categories
                          .where((c) => c != 'All Shoes')
                          .map(
                            (c) => FilterChip(
                              label: Text(categoryLabel(c)),
                              selected: _selectedCategories.contains(c),
                              onSelected: (value) {
                                setState(() {
                                  if (value) {
                                    _selectedCategories.add(c);
                                  } else {
                                    _selectedCategories.remove(c);
                                  }
                                });
                              },
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '"Tất cả giày" luôn được thêm tự động.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Text(
                          'Màu sắc, size và tồn kho',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const Spacer(),
                        OutlinedButton.icon(
                          onPressed: () {
                            setState(() => _colors.add(_ColorDraft()));
                          },
                          icon: const Icon(Icons.add),
                          label: const Text('Thêm màu'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(_colors.length, _colorCard),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _isActive,
                      onChanged: (v) => setState(() => _isActive = v),
                      title: const Text('Đang kinh doanh'),
                      subtitle: const Text(
                        'Tắt để ẩn sản phẩm khỏi ứng dụng khách hàng',
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: AppColors.danger),
                        ),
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
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _preview,
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Xem trước'),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text('Hủy bỏ'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    style: primaryButton(),
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(_isEdit ? 'Lưu thay đổi' : 'Thêm sản phẩm'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
