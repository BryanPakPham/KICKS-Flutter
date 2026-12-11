import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/category_label.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

// Xem trước sản phẩm giống cách hiển thị với khách hàng
Future<void> showProductPreview(
  BuildContext context, {
  required String name,
  required String brand,
  required double price,
  required String description,
  required List<String> categories,
  required List<AdminColor> colors,
  required bool isActive,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _PreviewBody(
            name: name,
            brand: brand,
            price: price,
            description: description,
            categories: categories,
            colors: colors,
            isActive: isActive,
          ),
        ),
      );
    },
  );
}

class _PreviewBody extends StatefulWidget {
  final String name;
  final String brand;
  final double price;
  final String description;
  final List<String> categories;
  final List<AdminColor> colors;
  final bool isActive;

  const _PreviewBody({
    required this.name,
    required this.brand,
    required this.price,
    required this.description,
    required this.categories,
    required this.colors,
    required this.isActive,
  });

  @override
  State<_PreviewBody> createState() => _PreviewBodyState();
}

class _PreviewBodyState extends State<_PreviewBody> {
  int _colorIndex = 0;
  bool _top = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final color = colors.isEmpty ? null : colors[_colorIndex];
    final image = color == null
        ? ''
        : (_top && color.topImage.isNotEmpty
            ? color.topImage
            : color.sideImage);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'XEM TRƯỚC SẢN PHẨM',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 24,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: 300,
                    child: Column(
                      children: [
                        Container(
                          height: 260,
                          width: 300,
                          color: AppColors.background,
                          child: image.isEmpty
                              ? const Icon(Icons.image_outlined, size: 48)
                              : ProductThumb(image, size: 260),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ChoiceChip(
                              label: const Text('Side View'),
                              selected: !_top,
                              onSelected: (_) => setState(() => _top = false),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('Top View'),
                              selected: _top,
                              onSelected: (_) => setState(() => _top = true),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 380,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!widget.isActive)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Pill('ĐANG ẨN', color: AppColors.muted),
                          ),
                        if (widget.brand.isNotEmpty)
                          Text(
                            widget.brand.toUpperCase(),
                            style: const TextStyle(
                              color: AppColors.muted,
                              letterSpacing: 2,
                              fontSize: 12,
                            ),
                          ),
                        Text(
                          widget.name.isEmpty ? '(Chưa có tên)' : widget.name,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          formatPrice(widget.price),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.description,
                          style: const TextStyle(
                            color: AppColors.muted,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'MÀU SẮC',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: List.generate(colors.length, (i) {
                            return ChoiceChip(
                              label: Text(colors[i].name),
                              selected: i == _colorIndex,
                              onSelected: (_) =>
                                  setState(() => _colorIndex = i),
                            );
                          }),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'SIZE',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: (color?.sizes ?? const <String>[])
                              .map((s) => Chip(label: Text(s)))
                              .toList(),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 6,
                          children: widget.categories
                              .map(
                                (c) => Chip(
                                  label: Text(categoryLabel(c)),
                                  visualDensity: VisualDensity.compact,
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
