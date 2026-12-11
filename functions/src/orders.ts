import './admin';
import {
  DocumentReference,
  FieldValue,
  Firestore,
  Timestamp,
  getFirestore,
} from 'firebase-admin/firestore';
import {HttpsError, onCall} from 'firebase-functions/v2/https';
import {auditData, newAuditRef} from './audit';
import {Caller, requireAuth, requireStaff} from './auth';
import {
  CouponData,
  DiscountType,
  MAX_LINES,
  MAX_QTY_PER_LINE,
  OrderStatus,
  ORDER_STATUSES,
  PAYMENT_METHODS,
  PaymentMethod,
  cartItemId,
  canTransition,
  computePricing,
  customerCancelBlockedReason,
  staffCancelBlockedReason,
  validateCoupon,
  variantId,
} from './logic';
import {
  asArray,
  asInt,
  asObject,
  asString,
} from './validate';

type Data = Record<string, unknown>;

// ---------------------------------------------------------------------
// Chuyển document coupons/{CODE} thành CouponData
// ---------------------------------------------------------------------
export function couponFromDoc(code: string, d: Data): CouponData {
  const toDate = (v: unknown): Date | null =>
    v instanceof Timestamp ? v.toDate() : null;

  return {
    code,
    description: (d['description'] as string | undefined) ?? '',
    discountType: (d['discountType'] as DiscountType | undefined) ?? 'fixed',
    discountValue: Number(d['discountValue'] ?? 0),
    minimumOrder: Number(d['minimumOrder'] ?? 0),
    maximumDiscount:
      d['maximumDiscount'] == null ? null : Number(d['maximumDiscount']),
    usageLimit: Number(d['usageLimit'] ?? 0),
    usedCount: Number(d['usedCount'] ?? 0),
    startAt: toDate(d['startAt']),
    expiresAt: toDate(d['expiresAt']),
    isActive: d['isActive'] !== false,
  };
}

interface OrderLineInput {
  productId: number;
  colorName: string;
  size: string;
  quantity: number;
}

interface AddressInput {
  fullName: string;
  phoneNumber: string;
  streetAddress: string;
  ward: string;
  province: string;
}

function parseCreateOrder(raw: unknown) {
  const data = asObject(raw, 'Dữ liệu đặt hàng');

  const requestId = asString(data['requestId'], 'Mã yêu cầu', {max: 64});
  if (!/^[A-Za-z0-9_-]{16,64}$/.test(requestId)) {
    throw new HttpsError('invalid-argument', 'Mã yêu cầu không hợp lệ');
  }

  const itemsRaw = asArray(data['items'], 'Danh sách sản phẩm', MAX_LINES);
  if (itemsRaw.length === 0) {
    throw new HttpsError('invalid-argument', 'Giỏ hàng đang trống');
  }

  const items: OrderLineInput[] = itemsRaw.map((it, i) => {
    const o = asObject(it, `Sản phẩm #${i + 1}`);
    return {
      productId: asInt(o['productId'], 'Mã sản phẩm', {min: 1}),
      colorName: asString(o['colorName'], 'Màu', {max: 60}),
      size: asString(o['size'], 'Size', {max: 20}),
      quantity: asInt(o['quantity'], 'Số lượng', {
        min: 1,
        max: MAX_QTY_PER_LINE,
      }),
    };
  });

  const a = asObject(data['address'], 'Địa chỉ giao hàng');
  const address: AddressInput = {
    fullName: asString(a['fullName'], 'Họ tên người nhận', {max: 100}),
    phoneNumber: asString(a['phoneNumber'], 'Số điện thoại', {max: 20}),
    streetAddress: asString(a['streetAddress'], 'Địa chỉ', {max: 200}),
    ward: asString(a['ward'], 'Phường/Xã', {max: 100, optional: true}),
    province: asString(a['province'], 'Tỉnh/Thành phố', {max: 100}),
  };

  const paymentMethod = asString(data['paymentMethod'], 'Phương thức thanh toán', {
    max: 30,
  }) as PaymentMethod;
  if (!PAYMENT_METHODS.includes(paymentMethod)) {
    throw new HttpsError('invalid-argument', 'Phương thức thanh toán không hợp lệ');
  }

  const couponCodeRaw = asString(data['couponCode'], 'Mã giảm giá', {
    max: 40,
    optional: true,
  });
  const couponCode = couponCodeRaw ? couponCodeRaw.toUpperCase() : '';
  if (couponCode && !/^[A-Z0-9_-]{3,40}$/.test(couponCode)) {
    throw new HttpsError('invalid-argument', 'Mã giảm giá không hợp lệ');
  }

  const note = asString(data['note'], 'Ghi chú', {max: 200, optional: true});

  return {requestId, items, address, paymentMethod, couponCode, note};
}

// =====================================================================
// createOrder - KHÁCH HÀNG ĐẶT HÀNG
// - Giá lấy từ Firestore (không tin client)
// - Kiểm tra & trừ tồn kho trong 1 transaction (chống đặt vượt kho)
// - Idempotent: gọi lại cùng requestId trả về đơn cũ, không trừ kho lần 2
// - THỜI ĐIỂM TRỪ KHO: ngay khi đặt hàng thành công (giữ chỗ)
// =====================================================================
export const createOrder = onCall(async (request) => {
  const uid = requireAuth(request);
  const input = parseCreateOrder(request.data);
  const db = getFirestore();
  const email = (request.auth!.token.email as string | undefined) ?? '';

  const orderRef = db
    .collection('users')
    .doc(uid)
    .collection('orders')
    .doc(input.requestId);

  const orderId = await db.runTransaction(async (tx) => {
    // ---- 1. ĐỌC ----
    const existing = await tx.get(orderRef);
    if (existing.exists) return orderRef.id; // gọi lặp -> trả đơn cũ

    // Gộp các dòng trùng biến thể
    const lines = new Map<string, OrderLineInput & {vid: string}>();
    for (const it of input.items) {
      const vid = variantId(it.colorName, it.size);
      const key = `${it.productId}|${vid}`;
      const prev = lines.get(key);
      if (prev) {
        prev.quantity += it.quantity;
        if (prev.quantity > MAX_QTY_PER_LINE) {
          throw new HttpsError(
            'invalid-argument',
            `Mỗi sản phẩm tối đa ${MAX_QTY_PER_LINE} đôi cho một biến thể`,
          );
        }
      } else {
        lines.set(key, {...it, vid});
      }
    }
    const lineList = [...lines.values()];

    const productIds = [...new Set(lineList.map((l) => l.productId))];
    const productRefs = productIds.map((id) =>
      db.collection('products').doc(String(id)),
    );
    const variantRefs = lineList.map((l) =>
      db
        .collection('products')
        .doc(String(l.productId))
        .collection('variants')
        .doc(l.vid),
    );
    const couponRef = input.couponCode
      ? db.collection('coupons').doc(input.couponCode)
      : null;

    const reads: DocumentReference[] = [...productRefs, ...variantRefs];
    if (couponRef) reads.push(couponRef);
    const snaps = await tx.getAll(...reads);

    const productSnaps = snaps.slice(0, productRefs.length);
    const variantSnaps = snaps.slice(
      productRefs.length,
      productRefs.length + variantRefs.length,
    );
    const couponSnap = couponRef ? snaps[snaps.length - 1] : null;

    const productById = new Map<number, Data>();
    productSnaps.forEach((s, i) => {
      if (!s.exists) {
        throw new HttpsError('failed-precondition', 'Sản phẩm không tồn tại');
      }
      productById.set(productIds[i], s.data() as Data);
    });

    // ---- 2. KIỂM TRA ----
    const orderItems: Data[] = [];

    lineList.forEach((line, i) => {
      const product = productById.get(line.productId)!;
      const name = String(product['name'] ?? '');

      if (product['isActive'] === false) {
        throw new HttpsError(
          'failed-precondition',
          `Sản phẩm "${name}" đã ngừng kinh doanh`,
        );
      }

      const colors = (product['colors'] as Data[] | undefined) ?? [];
      const color = colors.find((c) => c['name'] === line.colorName);
      const sizes = (color?.['sizes'] as string[] | undefined) ?? [];
      if (!color || !sizes.includes(line.size)) {
        throw new HttpsError(
          'failed-precondition',
          `Sản phẩm "${name}" không có màu ${line.colorName} size ${line.size}`,
        );
      }

      const vSnap = variantSnaps[i];
      const stock = vSnap.exists ? Number(vSnap.data()?.['stock'] ?? 0) : 0;
      if (stock < line.quantity) {
        const msg =
          stock <= 0
            ? `"${name}" (${line.colorName}, size ${line.size}) đã hết hàng`
            : `"${name}" (${line.colorName}, size ${line.size}) ` +
              `chỉ còn ${stock} sản phẩm trong kho`;
        throw new HttpsError('failed-precondition', msg);
      }

      orderItems.push({
        productId: line.productId,
        productCode: String(product['productCode'] ?? ''),
        name,
        colorName: line.colorName,
        size: line.size,
        image: String(color['sideImage'] ?? ''),
        unitPrice: Number(product['price'] ?? 0),
        quantity: line.quantity,
      });
    });

    // Mã giảm giá
    let coupon: CouponData | null = null;
    const subtotal = orderItems.reduce(
      (s, it) => s + Number(it['unitPrice']) * Number(it['quantity']),
      0,
    );
    if (couponRef && couponSnap) {
      if (!couponSnap.exists) {
        throw new HttpsError('failed-precondition', 'Mã giảm giá không tồn tại');
      }
      coupon = couponFromDoc(couponRef.id, couponSnap.data() as Data);
      const reason = validateCoupon(coupon, subtotal, new Date());
      if (reason) throw new HttpsError('failed-precondition', reason);
    }

    const pricing = computePricing(
      orderItems.map((it) => ({
        unitPrice: Number(it['unitPrice']),
        quantity: Number(it['quantity']),
      })),
      coupon,
    );

    // ---- 3. GHI ----
    lineList.forEach((line, i) => {
      tx.update(variantRefs[i], {
        stock: FieldValue.increment(-line.quantity),
        updatedAt: FieldValue.serverTimestamp(),
      });
    });

    if (couponRef && coupon) {
      tx.update(couponRef, {usedCount: FieldValue.increment(1)});
    }

    const now = Timestamp.now();
    const a = input.address;
    const fullAddress = [a.streetAddress, a.ward, a.province]
      .filter((p) => p.trim().length > 0)
      .join(', ');

    tx.set(orderRef, {
      userId: uid,
      customerEmail: email,
      requestId: input.requestId,
      code: generateOrderCode(now),
      items: orderItems,
      subtotal: pricing.subtotal,
      shippingFee: pricing.shippingFee,
      discount: pricing.discount,
      total: pricing.total,
      couponCode: pricing.couponCode,
      paymentMethod: input.paymentMethod,
      // COD thu tiền khi giao; các phương thức còn lại đang MÔ PHỎNG đã thanh toán
      paymentStatus: input.paymentMethod === 'cod' ? 'unpaid' : 'paid',
      status: 'pending',
      history: [{status: 'pending', at: now}],
      recipientName: a.fullName,
      phoneNumber: a.phoneNumber,
      fullAddress,
      note: input.note,
      createdAt: now,
      // Cờ kho: dùng để hoàn kho đúng 1 lần khi hủy
      stockDeducted: true,
      stockRestored: false,
    });

    // Xóa các dòng đã đặt khỏi giỏ hàng
    for (const line of lineList) {
      tx.delete(
        db
          .collection('users')
          .doc(uid)
          .collection('cart')
          .doc(cartItemId(line.productId, line.colorName, line.size)),
      );
    }

    return orderRef.id;
  });

  return {orderId};
});

function generateOrderCode(now: Timestamp): string {
  const d = now.toDate();
  const two = (n: number) => n.toString().padStart(2, '0');
  const date = `${two(d.getUTCFullYear() % 100)}${two(d.getUTCMonth() + 1)}${two(d.getUTCDate())}`;
  const suffix = Math.floor(Math.random() * 10000)
    .toString()
    .padStart(4, '0');
  return `KS${date}-${suffix}`;
}

// =====================================================================
// HỦY ĐƠN (dùng chung cho khách hàng và admin)
// - Idempotent: đơn đã hủy -> trả về, KHÔNG hoàn kho lần 2
// - Hoàn kho đúng 1 lần nhờ cờ stockRestored
// - Đơn cũ (trước khi có quản lý kho) có stockDeducted != true -> không hoàn
// =====================================================================
async function cancelOrderInternal(params: {
  db: Firestore;
  ownerUid: string;
  orderId: string;
  reason: string;
  actorUid: string;
  staff: Caller | null;
}): Promise<{alreadyCancelled: boolean}> {
  const {db, ownerUid, orderId, reason, actorUid, staff} = params;
  const orderRef = db
    .collection('users')
    .doc(ownerUid)
    .collection('orders')
    .doc(orderId);

  return db.runTransaction(async (tx) => {
    const snap = await tx.get(orderRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'Không tìm thấy đơn hàng');
    }
    const order = snap.data() as Data;
    const status = order['status'] as OrderStatus;

    if (status === 'cancelled') return {alreadyCancelled: true};

    const createdAt = (order['createdAt'] as Timestamp).toDate();
    const blocked = staff
      ? staffCancelBlockedReason(status)
      : customerCancelBlockedReason(status, createdAt, new Date());
    if (blocked) throw new HttpsError('failed-precondition', blocked);

    const needRestore =
      order['stockDeducted'] === true && order['stockRestored'] !== true;
    const items = (order['items'] as Data[] | undefined) ?? [];

    // ---- ĐỌC ----
    const variantRefs = needRestore
      ? items.map((it) =>
          db
            .collection('products')
            .doc(String(it['productId']))
            .collection('variants')
            .doc(variantId(String(it['colorName']), String(it['size']))),
        )
      : [];
    const couponCode = order['couponCode'] as string | null | undefined;
    const couponRef =
      needRestore && couponCode
        ? db.collection('coupons').doc(couponCode)
        : null;

    const reads: DocumentReference[] = [...variantRefs];
    if (couponRef) reads.push(couponRef);
    const snaps = reads.length > 0 ? await tx.getAll(...reads) : [];

    // ---- GHI ----
    if (needRestore) {
      items.forEach((it, i) => {
        const qty = Number(it['quantity'] ?? 0);
        const vSnap = snaps[i];
        if (vSnap.exists) {
          tx.update(variantRefs[i], {
            stock: FieldValue.increment(qty),
            updatedAt: FieldValue.serverTimestamp(),
          });
        } else {
          // Biến thể đã bị xóa: tạo lại để không mất hàng hoàn
          tx.set(variantRefs[i], {
            color: String(it['colorName']),
            size: String(it['size']),
            stock: qty,
            sku: '',
            updatedAt: FieldValue.serverTimestamp(),
          });
        }
      });

      if (couponRef) {
        const cSnap = snaps[snaps.length - 1];
        const used = Number(cSnap.data()?.['usedCount'] ?? 0);
        if (cSnap.exists && used > 0) {
          tx.update(couponRef, {usedCount: FieldValue.increment(-1)});
        }
      }
    }

    const now = Timestamp.now();
    tx.update(orderRef, {
      status: 'cancelled',
      cancelReason: reason,
      cancelledAt: now,
      cancelledBy: actorUid,
      ...(needRestore ? {stockRestored: true} : {}),
      // Đơn đã thanh toán online -> chờ hoàn tiền
      ...(order['paymentStatus'] === 'paid'
        ? {paymentStatus: 'refunding'}
        : {}),
      history: FieldValue.arrayUnion({status: 'cancelled', at: now}),
    });

    if (staff) {
      tx.set(
        newAuditRef(),
        auditData(staff, {
          action: 'cancel_order',
          targetType: 'order',
          targetId: `${ownerUid}/${orderId}`,
          oldValue: {status},
          newValue: {status: 'cancelled', reason, stockRestored: needRestore},
        }),
      );
    }

    return {alreadyCancelled: false};
  });
}

// ---------------------------------------------------------------------
// cancelOrder
//  - Khách hàng: chỉ hủy đơn của chính mình, theo điều kiện thời gian/trạng thái
//  - Admin: truyền thêm ownerUid để hủy đơn của khách (khi chưa giao thành công)
// ---------------------------------------------------------------------
export const cancelOrder = onCall(async (request) => {
  const uid = requireAuth(request);
  const data = asObject(request.data, 'Dữ liệu hủy đơn');
  const orderId = asString(data['orderId'], 'Mã đơn', {max: 64});
  const reason = asString(data['reason'], 'Lý do hủy', {max: 200});
  const ownerUidRaw = asString(data['ownerUid'], 'ownerUid', {
    max: 128,
    optional: true,
  });

  const db = getFirestore();
  const isOtherUser = ownerUidRaw !== '' && ownerUidRaw !== uid;

  let staff: Caller | null = null;
  if (isOtherUser) {
    staff = await requireStaff(request); // chỉ nhân viên được hủy đơn người khác
  }

  const result = await cancelOrderInternal({
    db,
    ownerUid: isOtherUser ? ownerUidRaw : uid,
    orderId,
    reason,
    actorUid: uid,
    staff,
  });

  return {ok: true, alreadyCancelled: result.alreadyCancelled};
});

// =====================================================================
// updateOrderStatus - ADMIN cập nhật trạng thái theo luồng hợp lệ
// pending -> confirmed -> shipping -> delivered (hoặc hủy trước khi giao xong)
// =====================================================================
export const updateOrderStatus = onCall(async (request) => {
  const staff = await requireStaff(request);
  const data = asObject(request.data, 'Dữ liệu cập nhật');
  const ownerUid = asString(data['ownerUid'], 'ownerUid', {max: 128});
  const orderId = asString(data['orderId'], 'Mã đơn', {max: 64});
  const target = asString(data['status'], 'Trạng thái', {
    max: 20,
  }) as OrderStatus;

  if (!ORDER_STATUSES.includes(target)) {
    throw new HttpsError('invalid-argument', 'Trạng thái không hợp lệ');
  }

  const db = getFirestore();

  if (target === 'cancelled') {
    const reason =
      asString(data['reason'], 'Lý do hủy', {max: 200, optional: true}) ||
      'Hủy bởi quản trị viên';
    const result = await cancelOrderInternal({
      db,
      ownerUid,
      orderId,
      reason,
      actorUid: staff.uid,
      staff,
    });
    return {ok: true, unchanged: result.alreadyCancelled};
  }

  const orderRef = db
    .collection('users')
    .doc(ownerUid)
    .collection('orders')
    .doc(orderId);

  const unchanged = await db.runTransaction(async (tx) => {
    const snap = await tx.get(orderRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'Không tìm thấy đơn hàng');
    }
    const order = snap.data() as Data;
    const current = order['status'] as OrderStatus;

    // Gọi lặp cùng trạng thái -> không ghi thêm lịch sử
    if (current === target) return true;

    if (!canTransition(current, target)) {
      throw new HttpsError(
        'failed-precondition',
        `Không thể chuyển đơn từ "${current}" sang "${target}"`,
      );
    }

    const now = Timestamp.now();
    tx.update(orderRef, {
      status: target,
      history: FieldValue.arrayUnion({status: target, at: now}),
      // COD: đã thu tiền khi giao thành công
      ...(target === 'delivered' && order['paymentMethod'] === 'cod'
        ? {paymentStatus: 'paid'}
        : {}),
    });

    tx.set(
      newAuditRef(),
      auditData(staff, {
        action: 'update_order_status',
        targetType: 'order',
        targetId: `${ownerUid}/${orderId}`,
        oldValue: {status: current},
        newValue: {status: target},
      }),
    );
    return false;
  });

  return {ok: true, unchanged};
});
