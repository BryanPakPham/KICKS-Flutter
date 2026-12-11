class ProductColor {
  final String name;
  final String sideImage;
  final String topImage;
  final List<String> sizes;

  ProductColor({
    required this.name,
    required this.sideImage,
    required this.topImage,
    required this.sizes,
  });

  // Đọc từ dữ liệu Firestore (products/{id}.colors[])
  factory ProductColor.fromMap(Map<String, dynamic> data) {
    return ProductColor(
      name: data['name'] as String? ?? '',
      sideImage: data['sideImage'] as String? ?? '',
      topImage: data['topImage'] as String? ?? '',
      sizes: ((data['sizes'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}
