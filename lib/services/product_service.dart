import 'package:cloud_firestore/cloud_firestore.dart';

import '../Models/product.dart';

// Sản phẩm, tồn kho và danh mục được lấy từ Firestore
// (do Admin Web quản lý). Khách hàng chỉ có quyền ĐỌC.
class ProductService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Quy tắc tạo khóa biến thể phải khớp với Cloud Functions
  static String variantKey(String color, String size) {
    return '${color}_$size'.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '-');
  }

  // Danh sách sản phẩm đang kinh doanh.
  // BẮT BUỘC có điều kiện isActive == true để khớp Security Rules.
  Stream<List<Product>> watchProducts() {
    return _firestore
        .collection('products')
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      final products =
          snapshot.docs.map(Product.fromFirestore).toList();

      products.sort((a, b) => a.id.compareTo(b.id));
      return products;
    });
  }

  // Tồn kho theo biến thể: { variantKey: số lượng }
  Stream<Map<String, int>> watchStock(int productId) {
    return _firestore
        .collection('products')
        .doc(productId.toString())
        .collection('variants')
        .snapshots()
        .map((snapshot) {
      final stock = <String, int>{};

      for (final doc in snapshot.docs) {
        stock[doc.id] = (doc.data()['stock'] as num?)?.toInt() ?? 0;
      }

      return stock;
    });
  }
}
