import './admin';
import {
  DocumentReference,
  FieldValue,
  Timestamp,
  getFirestore,
} from 'firebase-admin/firestore';
import {HttpsError, onCall} from 'firebase-functions/v2/https';
import {auditData, newAuditRef} from './audit';
import {requireStaff} from './auth';
import {DiscountType, slugify, variantId} from './logic';
import {
  asArray,
  asBool,
  asInt,
  asNumber,
  asObject,
  asOptionalDate,
  asString,
} from './validate';

type Data = Record<string, unknown>;

// =====================================================================
// SẢN PHẨM + BIẾN THỂ (màu x size) + TỒN KHO BAN ĐẦU
// Client KHÔNG ghi trực tiếp products / variants. Mọi thay đổi đi qua đây.
// =====================================================================

interface ColorInput {
  name: string;
  sideImage: string;
  topImage: string;
  sizes: string[];
  // tồn kho theo size (tùy chọn). Size không có trong map giữ nguyên tồn cũ (hoặc 0).
  stock: Record<string, number>;
  skuPrefix: string;
}

function parseColors(raw: unknown): ColorInput[] {
  const list = asArray(raw, 'Danh sách màu', 12);
  if (list.length === 0) {
    throw new HttpsError('invalid-argument', 'Sản phẩm cần ít nhất 1 màu');
  }

  const seen = new Set<string>();
  return list.map((c, i) => {
    const o = asObject(c, `Màu #${i + 1}`);
    const name = asString(o['name'], 'Tên màu', {max: 40});
    if (seen.has(name.toLowerCase())) {
      throw new HttpsError('invalid-argument', `Màu "${name}" bị trùng`);
    }
    seen.add(name.toLowerCase());

    const sizesRaw = asArray(o['sizes'], `Size của màu ${name}`, 30);
    if (sizesRaw.length === 0) {
      throw new HttpsError(
        'invalid-argument',
        `Màu "${name}" cần ít nhất 1 size`,
      );
    }
    const sizes = [
      ...new Set(sizesRaw.map((s) => asString(s, 'Size', {max: 10}))),
    ];

    const stockObj =
      o['stock'] === undefined ? {} : asObject(o['stock'], 'Tồn kho');
    const stock: Record<string, number> = {};
    for (const [size, qty] of Object.entries(stockObj)) {
      if (!sizes.includes(size)) continue;
      stock[size] = asInt(qty, `Tồn kho size ${size}`, {min: 0, max: 1_000_000});
    }

    return {
      name,
      sideImage: asString(o['sideImage'], 'Ảnh nghiêng', {max: 2000}),
      topImage: asString(o['topImage'], 'Ảnh trên', {max: 2000, optional: true}),
      sizes,
      stock,
      skuPrefix: asString(o['skuPrefix'], 'SKU', {max: 40, optional: true}),
    };
  });
}

export const upsertProduct = onCall(async (request) => {
  const staff = await requireStaff(request);
  const data = asObject(request.data, 'Dữ liệu sản phẩm');
  const db = getFirestore();

  const isUpdate = data['id'] !== undefined && data['id'] !== null;
  const givenId = isUpdate ? asInt(data['id'], 'Mã sản phẩm', {min: 1}) : 0;

  const name = asString(data['name'], 'Tên sản phẩm', {max: 200});
  const productCode = asString(data['productCode'], 'Mã sản phẩm', {max: 40});
  if (!/^[A-Za-z0-9._-]{2,40}$/.test(productCode)) {
    throw new HttpsError(
      'invalid-argument',
      'Mã sản phẩm chỉ gồm chữ, số, dấu . _ -',
    );
  }
  const brand = asString(data['brand'], 'Thương hiệu', {max: 60, optional: true});
  const price = asInt(data['price'], 'Giá', {min: 0, max: 1_000_000_000});
  const description = asString(data['description'], 'Mô tả', {
    max: 5000,
    optional: true,
  });
  const isActive = asBool(data['isActive'], 'Trạng thái kinh doanh');

  const categoriesRaw = asArray(data['categories'], 'Danh mục', 12).map((c) =>
    asString(c, 'Danh mục', {max: 60}),
  );
  const categories = [...new Set(['All Shoes', ...categoriesRaw])];

  const colors = parseColors(data['colors']);
  const slugInput = asString(data['slug'], 'Slug', {max: 200, optional: true});
  const slug = slugInput || slugify(name);

  const result = await db.runTransaction(async (tx) => {
    const counterRef = db.collection('meta').doc('counters');
    const dupQuery = db
      .collection('products')
      .where('productCode', '==', productCode)
      .limit(2);

    // ---- ĐỌC ----
    const counterSnap = isUpdate ? null : await tx.get(counterRef);
    const dupSnap = await tx.get(dupQuery);

    let id = givenId;
    if (!isUpdate) {
      id = Number(counterSnap?.data()?.['products'] ?? 0) + 1;
    }
    const productRef = db.collection('products').doc(String(id));
    const productSnap = await tx.get(productRef);
    const variantsCol = productRef.collection('variants');
    const oldVariants = await tx.get(variantsCol);

    if (isUpdate && !productSnap.exists) {
      throw new HttpsError('not-found', 'Không tìm thấy sản phẩm để cập nhật');
    }
    if (!isUpdate && productSnap.exists) {
      throw new HttpsError('aborted', 'Mã sản phẩm vừa được tạo, hãy thử lại');
    }
    if (dupSnap.docs.some((d) => d.id !== String(id))) {
      throw new HttpsError(
        'already-exists',
        `Mã sản phẩm "${productCode}" đã được dùng cho sản phẩm khác`,
      );
    }

    // ---- TÍNH BIẾN THỂ MỚI ----
    const oldStock = new Map<string, number>();
    oldVariants.docs.forEach((d) =>
      oldStock.set(d.id, Number(d.data()['stock'] ?? 0)),
    );

    const newVariants = new Map<string, Data>();
    for (const c of colors) {
      for (const size of c.sizes) {
        const vid = variantId(c.name, size);
        const stock =
          c.stock[size] !== undefined ? c.stock[size] : (oldStock.get(vid) ?? 0);
        newVariants.set(vid, {
          color: c.name,
          size,
          stock,
          sku: `${c.skuPrefix || productCode}-${c.name}-${size}`
            .replace(/\s+/g, '')
            .toUpperCase(),
          updatedAt: FieldValue.serverTimestamp(),
          updatedBy: staff.uid,
        });
      }
    }

    // ---- GHI ----
    const productDoc: Data = {
      id,
      productCode,
      name,
      slug,
      brand,
      price,
      description,
      categories,
      colors: colors.map((c) => ({
        name: c.name,
        sideImage: c.sideImage,
        topImage: c.topImage,
        sizes: c.sizes,
      })),
      isActive,
      updatedAt: FieldValue.serverTimestamp(),
      updatedBy: staff.uid,
    };
    if (!productSnap.exists) {
      productDoc['createdAt'] = FieldValue.serverTimestamp();
    }
    tx.set(productRef, productDoc, {merge: true});

    for (const [vid, v] of newVariants) {
      tx.set(variantsCol.doc(vid), v, {merge: true});
    }
    // Xóa biến thể không còn tồn tại (đã bỏ màu / size)
    for (const d of oldVariants.docs) {
      if (!newVariants.has(d.id)) tx.delete(d.ref);
    }

    if (!isUpdate) {
      tx.set(counterRef, {products: id}, {merge: true});
    }

    const old = productSnap.data();
    tx.set(
      newAuditRef(),
      auditData(staff, {
        action: isUpdate ? 'update_product' : 'create_product',
        targetType: 'product',
        targetId: String(id),
        oldValue: old
          ? {
              name: old['name'],
              price: old['price'],
              isActive: old['isActive'],
              categories: old['categories'],
            }
          : null,
        newValue: {name, price, isActive, categories},
      }),
    );

    return id;
  });

  return {ok: true, id: result};
});

// =====================================================================
// TỒN KHO: đặt tuyệt đối (stock) hoặc cộng/trừ (delta) theo từng biến thể
// =====================================================================
export const updateInventory = onCall(async (request) => {
  const staff = await requireStaff(request);
  const data = asObject(request.data, 'Dữ liệu tồn kho');
  const productId = asInt(data['productId'], 'Mã sản phẩm', {min: 1});
  const list = asArray(data['variants'], 'Danh sách biến thể', 200);
  if (list.length === 0) {
    throw new HttpsError('invalid-argument', 'Không có biến thể nào để cập nhật');
  }

  const db = getFirestore();
  const productRef = db.collection('products').doc(String(productId));

  const changes = await db.runTransaction(async (tx) => {
    const productSnap = await tx.get(productRef);
    if (!productSnap.exists) {
      throw new HttpsError('not-found', 'Không tìm thấy sản phẩm');
    }
    const colors = (productSnap.data()?.['colors'] as Data[] | undefined) ?? [];

    const parsed = list.map((it, i) => {
      const o = asObject(it, `Biến thể #${i + 1}`);
      const color = asString(o['color'], 'Màu', {max: 40});
      const size = asString(o['size'], 'Size', {max: 10});
      const c = colors.find((x) => x['name'] === color);
      if (!c || !((c['sizes'] as string[]) ?? []).includes(size)) {
        throw new HttpsError(
          'invalid-argument',
          `Sản phẩm không có biến thể ${color} / ${size}`,
        );
      }
      const hasStock = o['stock'] !== undefined;
      const hasDelta = o['delta'] !== undefined;
      if (hasStock === hasDelta) {
        throw new HttpsError(
          'invalid-argument',
          'Mỗi biến thể cần đúng một trong hai: stock hoặc delta',
        );
      }
      return {
        color,
        size,
        vid: variantId(color, size),
        stock: hasStock
          ? asInt(o['stock'], 'Tồn kho', {min: 0, max: 1_000_000})
          : null,
        delta: hasDelta
          ? asInt(o['delta'], 'Số lượng thay đổi', {
              min: -1_000_000,
              max: 1_000_000,
            })
          : null,
      };
    });

    const refs: DocumentReference[] = parsed.map((p) =>
      productRef.collection('variants').doc(p.vid),
    );
    const snaps = await tx.getAll(...refs);

    const out: Record<string, {old: number; new: number}> = {};
    parsed.forEach((p, i) => {
      const old = snaps[i].exists ? Number(snaps[i].data()?.['stock'] ?? 0) : 0;
      const next = p.stock !== null ? p.stock : old + (p.delta ?? 0);
      if (next < 0) {
        throw new HttpsError(
          'failed-precondition',
          `Tồn kho ${p.color}/${p.size} không thể âm (hiện còn ${old})`,
        );
      }
      out[p.vid] = {old, new: next};
      tx.set(
        refs[i],
        {
          color: p.color,
          size: p.size,
          stock: next,
          updatedAt: FieldValue.serverTimestamp(),
          updatedBy: staff.uid,
        },
        {merge: true},
      );
    });

    tx.set(
      newAuditRef(),
      auditData(staff, {
        action: 'update_inventory',
        targetType: 'product',
        targetId: String(productId),
        oldValue: Object.fromEntries(
          Object.entries(out).map(([k, v]) => [k, v.old]),
        ),
        newValue: Object.fromEntries(
          Object.entries(out).map(([k, v]) => [k, v.new]),
        ),
      }),
    );

    return out;
  });

  return {ok: true, changes};
});

// =====================================================================
// DANH MỤC
// =====================================================================
function categoryDocId(name: string): string {
  return slugify(name) || 'category';
}

export const upsertCategory = onCall(async (request) => {
  const staff = await requireStaff(request);
  const data = asObject(request.data, 'Dữ liệu danh mục');
  const name = asString(data['name'], 'Tên danh mục', {max: 60});
  const oldName = asString(data['oldName'], 'Tên cũ', {max: 60, optional: true});
  const sortOrder = asInt(data['sortOrder'] ?? 100, 'Thứ tự', {min: 0, max: 10000});

  if (name === 'All Shoes' || oldName === 'All Shoes') {
    throw new HttpsError(
      'failed-precondition',
      'Danh mục "All Shoes" là mặc định, không thể sửa',
    );
  }

  const db = getFirestore();
  const ref = db.collection('categories').doc(categoryDocId(name));

  await db.runTransaction(async (tx) => {
    const existing = await tx.get(ref);
    if (existing.exists && oldName === '') {
      throw new HttpsError('already-exists', 'Danh mục này đã tồn tại');
    }
    tx.set(ref, {name, sortOrder, updatedAt: FieldValue.serverTimestamp()});
    tx.set(
      newAuditRef(),
      auditData(staff, {
        action: oldName ? 'rename_category' : 'create_category',
        targetType: 'category',
        targetId: ref.id,
        oldValue: oldName ? {name: oldName} : null,
        newValue: {name},
      }),
    );
  });

  // Đổi tên: cập nhật các sản phẩm đang dùng danh mục cũ
  if (oldName && oldName !== name) {
    const oldRef = db.collection('categories').doc(categoryDocId(oldName));
    if (oldRef.id !== ref.id) await oldRef.delete();

    const products = await db
      .collection('products')
      .where('categories', 'array-contains', oldName)
      .get();
    let batch = db.batch();
    let n = 0;
    for (const p of products.docs) {
      batch.update(p.ref, {
        categories: FieldValue.arrayRemove(oldName),
      });
      batch.update(p.ref, {
        categories: FieldValue.arrayUnion(name),
      });
      n += 2;
      if (n >= 400) {
        await batch.commit();
        batch = db.batch();
        n = 0;
      }
    }
    if (n > 0) await batch.commit();
  }

  return {ok: true};
});

export const deleteCategory = onCall(async (request) => {
  const staff = await requireStaff(request);
  const data = asObject(request.data, 'Dữ liệu danh mục');
  const name = asString(data['name'], 'Tên danh mục', {max: 60});
  if (name === 'All Shoes') {
    throw new HttpsError('failed-precondition', 'Không thể xóa "All Shoes"');
  }

  const db = getFirestore();
  const used = await db
    .collection('products')
    .where('categories', 'array-contains', name)
    .limit(1)
    .get();
  if (!used.empty) {
    throw new HttpsError(
      'failed-precondition',
      'Danh mục đang được sản phẩm sử dụng, hãy gỡ khỏi sản phẩm trước',
    );
  }

  const ref = db.collection('categories').doc(categoryDocId(name));
  await ref.delete();
  await newAuditRef().set(
    auditData(staff, {
      action: 'delete_category',
      targetType: 'category',
      targetId: ref.id,
      oldValue: {name},
    }),
  );
  return {ok: true};
});

// =====================================================================
// MÃ GIẢM GIÁ  (doc id = CODE viết hoa)
// usedCount do server quản lý, admin không sửa được
// =====================================================================
export const upsertCoupon = onCall(async (request) => {
  const staff = await requireStaff(request);
  const data = asObject(request.data, 'Dữ liệu mã giảm giá');

  const code = asString(data['code'], 'Mã giảm giá', {max: 40}).toUpperCase();
  if (!/^[A-Z0-9_-]{3,40}$/.test(code)) {
    throw new HttpsError(
      'invalid-argument',
      'Mã chỉ gồm chữ, số, - _ (3-40 ký tự)',
    );
  }

  const discountType = asString(data['discountType'], 'Loại giảm giá', {
    max: 20,
  }) as DiscountType;
  if (!['percent', 'fixed', 'freeShipping'].includes(discountType)) {
    throw new HttpsError('invalid-argument', 'Loại giảm giá không hợp lệ');
  }

  let discountValue = 0;
  if (discountType === 'percent') {
    discountValue = asNumber(data['discountValue'], 'Phần trăm giảm', {
      min: 1,
      max: 100,
    });
  } else if (discountType === 'fixed') {
    discountValue = asNumber(data['discountValue'], 'Số tiền giảm', {
      min: 1,
      max: 1_000_000_000,
    });
  }

  const minimumOrder = asNumber(data['minimumOrder'] ?? 0, 'Đơn tối thiểu', {
    min: 0,
    max: 1_000_000_000,
  });
  const maximumDiscount =
    data['maximumDiscount'] === undefined || data['maximumDiscount'] === null
      ? null
      : asNumber(data['maximumDiscount'], 'Giảm tối đa', {
          min: 0,
          max: 1_000_000_000,
        });
  const usageLimit = asInt(data['usageLimit'] ?? 0, 'Giới hạn lượt dùng', {
    min: 0,
    max: 10_000_000,
  });
  const startAt = asOptionalDate(data['startAt'], 'Ngày bắt đầu');
  const expiresAt = asOptionalDate(data['expiresAt'], 'Ngày hết hạn');
  if (startAt && expiresAt && expiresAt.getTime() <= startAt.getTime()) {
    throw new HttpsError('invalid-argument', 'Ngày hết hạn phải sau ngày bắt đầu');
  }
  const isActive = asBool(data['isActive'], 'Trạng thái');
  const description = asString(data['description'], 'Mô tả', {
    max: 300,
    optional: true,
  });

  const db = getFirestore();
  const ref = db.collection('coupons').doc(code);

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const doc: Data = {
      code,
      description,
      discountType,
      discountValue,
      minimumOrder,
      maximumDiscount,
      usageLimit,
      startAt: startAt ? Timestamp.fromDate(startAt) : null,
      expiresAt: expiresAt ? Timestamp.fromDate(expiresAt) : null,
      isActive,
      updatedAt: FieldValue.serverTimestamp(),
      updatedBy: staff.uid,
    };
    if (!snap.exists) {
      doc['usedCount'] = 0;
      doc['createdAt'] = FieldValue.serverTimestamp();
    }
    tx.set(ref, doc, {merge: true});

    const old = snap.data();
    tx.set(
      newAuditRef(),
      auditData(staff, {
        action: snap.exists ? 'update_coupon' : 'create_coupon',
        targetType: 'coupon',
        targetId: code,
        oldValue: old
          ? {
              discountType: old['discountType'],
              discountValue: old['discountValue'],
              isActive: old['isActive'],
            }
          : null,
        newValue: {discountType, discountValue, isActive},
      }),
    );
  });

  return {ok: true};
});
