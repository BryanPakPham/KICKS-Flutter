import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Các chức năng quản trị có thể dùng Firestore trên Firebase Spark.
// Security Rules là lớp bảo vệ bắt buộc; kiểm tra phía client chỉ để báo lỗi rõ.
class SparkApi {
  SparkApi._();
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static bool supports(String name) => const {
    'upsertProduct', 'updateInventory', 'upsertCategory',
    'deleteCategory', 'upsertCoupon',
  }.contains(name);

  static Future<Map<String, dynamic>> call(
      String name, Map<String, dynamic> data) async {
    final uid = await _staffUid();
    switch (name) {
      case 'upsertProduct':
        return _upsertProduct(data, uid);
      case 'updateInventory':
        return _updateInventory(data);
      case 'upsertCategory':
        return _upsertCategory(data, uid);
      case 'deleteCategory':
        return _deleteCategory(data);
      case 'upsertCoupon':
        return _upsertCoupon(data, uid);
      default:
        throw StateError('Chức năng chưa hỗ trợ trong bản Spark');
    }
  }

  static Future<String> _staffUid() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Vui lòng đăng nhập Admin');
    final token = await user.getIdTokenResult(true);
    final role = token.claims?['role'];
    if ((role != 'admin' && role != 'super_admin') ||
        token.claims?['active'] == false) {
      throw StateError('Tài khoản chưa được cấp quyền Admin');
    }
    final staff = await _db.collection('users').doc(user.uid).get();
    if (!staff.exists || staff.data()?['role'] != role ||
        staff.data()?['isActive'] == false) {
      throw StateError('Hồ sơ Admin chưa có quyền hoặc đã bị khóa');
    }
    return user.uid;
  }

  static String _variantId(String color, String size) =>
      '${color}_$size'.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');

  static String _slug(String source) {
    var text = source.toLowerCase().replaceAll('đ', 'd');
    const from = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹ';
    const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyy';
    for (var i = 0; i < from.length && i < to.length; i++) {
      text = text.replaceAll(from[i], to[i]);
    }
    return text.replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  static int _int(Object? v, [int fallback = 0]) =>
      v is num ? v.toInt() : int.tryParse('$v') ?? fallback;

  static Future<Map<String, dynamic>> _upsertProduct(
      Map<String, dynamic> input, String uid) async {
    final name = (input['name'] ?? '').toString().trim();
    final code = (input['productCode'] ?? '').toString().trim();
    final price = _int(input['price'], -1);
    if (name.isEmpty || name.length > 200 ||
        !RegExp(r'^[A-Za-z0-9._-]{2,40}$').hasMatch(code) ||
        price < 0 || price > 1000000000) {
      throw StateError('Tên, mã hoặc giá sản phẩm không hợp lệ');
    }
    final rawColors = (input['colors'] as List?) ?? [];
    if (rawColors.isEmpty || rawColors.length > 12) {
      throw StateError('Sản phẩm phải có 1 đến 12 màu');
    }
    final colors = rawColors
        .map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final rawCategories = ((input['categories'] as List?) ?? [])
        .map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    final categories = <String>{'All Shoes', ...rawCategories}.toList();
    final givenId = _int(input['id']);
    final isEdit = givenId > 0;
    final previousCodeMatches = await _db.collection('products')
        .where('productCode', isEqualTo: code).limit(3).get();
    if (previousCodeMatches.docs.any((d) => d.id != '$givenId')) {
      throw StateError('Mã sản phẩm "$code" đã được sử dụng');
    }
    // Dự phòng khi DB có sản phẩm seed nhưng chưa có meta/counters.
    int currentMaxId = 0;
    if (!isEdit) {
      final latest = await _db.collection('products')
          .orderBy('id', descending: true).limit(1).get();
      if (latest.docs.isNotEmpty) {
        currentMaxId = _int(latest.docs.first.data()['id']);
      }
    }
    final oldVariantDocs = isEdit
        ? (await _db.collection('products').doc('$givenId')
            .collection('variants').get()).docs
        : <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    final oldStock = <String, int>{
      for (final doc in oldVariantDocs) doc.id: _int(doc.data()['stock'])
    };
    final newVariants = <String, Map<String, dynamic>>{};
    final safeColors = <Map<String, dynamic>>[];
    for (final color in colors) {
      final colorName = (color['name'] ?? '').toString().trim();
      final side = (color['sideImage'] ?? '').toString().trim();
      final top = (color['topImage'] ?? '').toString().trim();
      final sizes = ((color['sizes'] as List?) ?? [])
          .map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toSet().toList();
      if (colorName.isEmpty || side.isEmpty || sizes.isEmpty || sizes.length > 30) {
        throw StateError('Mỗi màu phải có tên, ảnh nghiêng và ít nhất 1 size');
      }
      safeColors.add({'name': colorName, 'sideImage': side,
        'topImage': top, 'sizes': sizes});
      final stock = Map<String, dynamic>.from((color['stock'] as Map?) ?? {});
      for (final size in sizes) {
        final vid = _variantId(colorName, size);
        if (newVariants.containsKey(vid)) {
          throw StateError('Trùng khóa biến thể: $colorName / $size');
        }
        final next = stock.containsKey(size)
            ? _int(stock[size], -1) : (oldStock[vid] ?? 0);
        if (next < 0 || next > 1000000) {
          throw StateError('Tồn kho không hợp lệ cho $colorName / $size');
        }
        newVariants[vid] = {
          'color': colorName, 'size': size, 'stock': next,
          'sku': '${code}-${colorName}-${size}'
              .replaceAll(RegExp(r'\s+'), '').toUpperCase(),
          'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': uid,
        };
      }
    }
    if (newVariants.length > 180 || oldVariantDocs.length > 180) {
      throw StateError('Quá nhiều biến thể để cập nhật cùng lúc');
    }
    final counter = _db.collection('meta').doc('counters');
    final result = await _db.runTransaction<int>((tx) async {
      final counterSnap = isEdit ? null : await tx.get(counter);
      final id = isEdit ? givenId : math.max(
          _int(counterSnap?.data()?['products']), currentMaxId) + 1;
      final productRef = _db.collection('products').doc('$id');
      final oldProduct = await tx.get(productRef);
      if (isEdit && !oldProduct.exists) throw StateError('Không tìm thấy sản phẩm');
      if (!isEdit && oldProduct.exists) throw StateError('Trùng ID sản phẩm, thử lại');
      final productDoc = <String, dynamic>{
        'id': id, 'productCode': code, 'name': name,
        'slug': ((input['slug'] ?? '').toString().trim().isNotEmpty
            ? input['slug'].toString().trim() : _slug(name)),
        'brand': (input['brand'] ?? '').toString().trim(),
        'price': price,
        'description': (input['description'] ?? '').toString().trim(),
        'categories': categories, 'colors': safeColors,
        'isActive': input['isActive'] == true,
        'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': uid,
        if (!oldProduct.exists) 'createdAt': FieldValue.serverTimestamp(),
      };
      tx.set(productRef, productDoc, SetOptions(merge: true));
      final variantCol = productRef.collection('variants');
      for (final item in newVariants.entries) {
        tx.set(variantCol.doc(item.key), item.value, SetOptions(merge: true));
      }
      for (final old in oldVariantDocs) {
        if (!newVariants.containsKey(old.id)) {
          tx.delete(variantCol.doc(old.id));
        }
      }
      if (!isEdit) tx.set(counter, {'products': id}, SetOptions(merge: true));
      return id;
    });
    return {'ok': true, 'id': result};
  }

  static Future<Map<String, dynamic>> _updateInventory(
      Map<String, dynamic> input) async {
    final productId = _int(input['productId']);
    final items = (input['variants'] as List?) ?? [];
    if (productId <= 0 || items.isEmpty) throw StateError('Thiếu thông tin tồn kho');
    final productRef = _db.collection('products').doc('$productId');
    await _db.runTransaction((tx) async {
      final product = await tx.get(productRef);
      if (!product.exists) throw StateError('Không tìm thấy sản phẩm');
      final data = product.data() ?? {};
      final colors = ((data['colors'] as List?) ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final parsed = <({DocumentReference<Map<String, dynamic>> ref,
            String color, String size, int? stock, int? delta})>[];
      for (final raw in items) {
        final item = Map<String, dynamic>.from(raw as Map);
        final color = (item['color'] ?? '').toString();
        final size = (item['size'] ?? '').toString();
        if (!colors.any((c) => c['name'] == color &&
            ((c['sizes'] as List?) ?? []).contains(size))) {
          throw StateError('Sản phẩm không có biến thể $color / $size');
        }
        final hasStock = item.containsKey('stock');
        final hasDelta = item.containsKey('delta');
        if (hasStock == hasDelta) throw StateError('Chỉ chọn stock hoặc delta');
        parsed.add((ref: productRef.collection('variants')
            .doc(_variantId(color, size)), color: color, size: size,
            stock: hasStock ? _int(item['stock'], -1) : null,
            delta: hasDelta ? _int(item['delta']) : null));
      }
      final snaps = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final item in parsed) {
        snaps.add(await tx.get(item.ref));
      }
      for (var i = 0; i < parsed.length; i++) {
        if (!snaps[i].exists) throw StateError('Biến thể chưa được tạo');
        final oldStock = _int(snaps[i].data()?['stock']);
        final next = parsed[i].stock ?? (oldStock + (parsed[i].delta ?? 0));
        if (next < 0 || next > 1000000) throw StateError('Tồn kho không hợp lệ');
        tx.update(parsed[i].ref, {'stock': next,
          'updatedAt': FieldValue.serverTimestamp()});
      }
    });
    return {'ok': true};
  }

  static Future<Map<String, dynamic>> _upsertCategory(
      Map<String, dynamic> input, String uid) async {
    final name = (input['name'] ?? '').toString().trim();
    final oldName = (input['oldName'] ?? '').toString().trim();
    final order = _int(input['sortOrder'], 100);
    if (name.isEmpty || name.length > 60 ||
        name == 'All Shoes' || oldName == 'All Shoes') {
      throw StateError('Tên danh mục không hợp lệ');
    }
    final ref = _db.collection('categories').doc(_slug(name));
    final same = await ref.get();
    if (oldName.isEmpty && same.exists) throw StateError('Danh mục đã tồn tại');
    if (oldName.isNotEmpty && oldName != name && same.exists) {
      throw StateError('Tên danh mục đã tồn tại');
    }
    await ref.set({'name': name, 'sortOrder': order,
      'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': uid},
        SetOptions(merge: true));
    if (oldName.isNotEmpty && oldName != name) {
      final products = await _db.collection('products')
          .where('categories', arrayContains: oldName).get();
      for (final product in products.docs) {
        final categories = ((product.data()['categories'] as List?) ?? [])
            .map((e) => e.toString()).toSet();
        categories.remove(oldName);
        categories.add(name);
        await product.reference.update({'categories': categories.toList(),
          'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': uid});
      }
      final oldRef = _db.collection('categories').doc(_slug(oldName));
      if (oldRef.id != ref.id) await oldRef.delete();
    }
    return {'ok': true};
  }

  static Future<Map<String, dynamic>> _deleteCategory(
      Map<String, dynamic> input) async {
    final name = (input['name'] ?? '').toString().trim();
    if (name == 'All Shoes' || name.isEmpty) {
      throw StateError('Không được xóa danh mục mặc định');
    }
    final used = await _db.collection('products')
        .where('categories', arrayContains: name).limit(1).get();
    if (used.docs.isNotEmpty) {
      throw StateError('Danh mục đang được sản phẩm sử dụng');
    }
    await _db.collection('categories').doc(_slug(name)).delete();
    return {'ok': true};
  }

  static Future<Map<String, dynamic>> _upsertCoupon(
      Map<String, dynamic> input, String uid) async {
    final code = (input['code'] ?? '').toString().trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9_-]{3,40}$').hasMatch(code)) {
      throw StateError('Mã giảm giá không hợp lệ');
    }
    final type = (input['discountType'] ?? '').toString();
    if (!['percent', 'fixed', 'freeShipping'].contains(type)) {
      throw StateError('Loại giảm giá không hợp lệ');
    }
    final value = (input['discountValue'] as num?) ?? 0;
    if ((type == 'percent' && (value <= 0 || value > 100)) ||
        (type == 'fixed' && value <= 0)) {
      throw StateError('Giá trị giảm không hợp lệ');
    }
    Timestamp? timestamp(String key) {
      final raw = input[key];
      if (raw == null || raw.toString().isEmpty) return null;
      return Timestamp.fromDate(DateTime.parse(raw.toString()).toUtc());
    }
    final startAt = timestamp('startAt');
    final expiresAt = timestamp('expiresAt');
    if (startAt != null && expiresAt != null &&
        !expiresAt.toDate().isAfter(startAt.toDate())) {
      throw StateError('Ngày hết hạn phải sau ngày bắt đầu');
    }
    final ref = _db.collection('coupons').doc(code);
    await _db.runTransaction((tx) async {
      final old = await tx.get(ref);
      final doc = <String, dynamic>{
        'code': code, 'description': (input['description'] ?? '').toString(),
        'discountType': type, 'discountValue': type == 'freeShipping' ? 0 : value,
        'minimumOrder': (input['minimumOrder'] as num?) ?? 0,
        'maximumDiscount': input['maximumDiscount'],
        'usageLimit': _int(input['usageLimit']),
        'startAt': startAt, 'expiresAt': expiresAt,
        'isActive': input['isActive'] == true,
        'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': uid,
        if (!old.exists) 'createdAt': FieldValue.serverTimestamp(),
        if (!old.exists) 'usedCount': 0,
      };
      tx.set(ref, doc, SetOptions(merge: true));
    });
    return {'ok': true};
  }
}
