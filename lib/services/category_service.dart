import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/product_data.dart';

// Danh mục sản phẩm do Admin quản lý trên Firestore.
// Nếu chưa có dữ liệu (chưa seed) thì dùng danh sách mặc định trong app.
class CategoryService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<List<String>> watchCategories() {
    return _firestore.collection('categories').snapshots().map((snapshot) {
      final items = snapshot.docs
          .map(
            (doc) => MapEntry(
              doc.data()['name'] as String? ?? '',
              (doc.data()['sortOrder'] as num?)?.toInt() ?? 100,
            ),
          )
          .where((entry) => entry.key.isNotEmpty)
          .toList();

      if (items.isEmpty) return List<String>.from(productCategories);

      items.sort((a, b) => a.value.compareTo(b.value));

      final names = items.map((e) => e.key).toList();

      // "All Shoes" luôn nằm đầu danh sách
      names.remove('All Shoes');
      names.insert(0, 'All Shoes');

      return names;
    });
  }
}
