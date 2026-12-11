import 'package:cloud_firestore/cloud_firestore.dart';

import 'product_color.dart';

class Product {
  final int id;
  final String productCode;
  final String name;
  final String slug;
  final double price;
  final String description;
  final List<String> categories;
  final List<ProductColor> colors;

  // Bổ sung khi chuyển sang Firestore (có giá trị mặc định
  // để dữ liệu cũ trong product_data.dart vẫn dùng được)
  final String brand;
  final bool isActive;

  Product({
    required this.id,
    required this.productCode,
    required this.name,
    required this.slug,
    required this.price,
    required this.description,
    required this.categories,
    required this.colors,
    this.brand = '',
    this.isActive = true,
  });

  // Đọc sản phẩm từ products/{productId}
  factory Product.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? {};

    return Product(
      id: (data['id'] as num?)?.toInt() ??
          int.tryParse(document.id) ??
          0,
      productCode: data['productCode'] as String? ?? '',
      name: data['name'] as String? ?? '',
      slug: data['slug'] as String? ?? '',
      price: (data['price'] as num?)?.toDouble() ?? 0,
      description: data['description'] as String? ?? '',
      categories: ((data['categories'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      colors: ((data['colors'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => ProductColor.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      brand: data['brand'] as String? ?? '',
      isActive: data['isActive'] as bool? ?? true,
    );
  }
}
