import test from 'node:test';
import assert from 'node:assert/strict';
import {
  CouponData,
  canTransition,
  cartItemId,
  computePricing,
  customerCancelBlockedReason,
  staffCancelBlockedReason,
  validateCoupon,
  variantId,
  slugify,
} from '../src/logic';

const base: CouponData = {
  code: 'KICKS10',
  discountType: 'percent',
  discountValue: 10,
  minimumOrder: 1000000,
  maximumDiscount: 300000,
  usageLimit: 0,
  usedCount: 0,
  isActive: true,
};

test('khóa biến thể / dòng giỏ hàng khớp quy tắc Flutter', () => {
  assert.equal(variantId('White', '8.5'), 'White_8-5');
  assert.equal(cartItemId(3, 'Black', '42'), '3_Black_42');
});

test('tính tiền: phí ship, miễn phí từ 2.000.000', () => {
  const a = computePricing([{ unitPrice: 1800000, quantity: 1 }], null);
  assert.equal(a.shippingFee, 30000);
  assert.equal(a.total, 1830000);
  const b = computePricing([{ unitPrice: 2200000, quantity: 1 }], null);
  assert.equal(b.shippingFee, 0);
  assert.equal(b.total, 2200000);
});

test('mã % có trần giảm tối đa', () => {
  const p = computePricing([{ unitPrice: 4299000, quantity: 1 }], base);
  assert.equal(p.discount, 300000); // 10% = 429.900 > trần 300.000
  assert.equal(p.total, 4299000 - 300000);
});

test('mã cố định không vượt quá tiền hàng', () => {
  const c: CouponData = {
    ...base,
    code: 'W',
    discountType: 'fixed',
    discountValue: 50000,
    minimumOrder: 0,
  };
  const p = computePricing([{ unitPrice: 20000, quantity: 1 }], c);
  assert.equal(p.discount, 20000);
});

test('freeShipping bỏ phí ship, không giảm tiền hàng', () => {
  const c: CouponData = {
    ...base,
    code: 'FS',
    discountType: 'freeShipping',
    discountValue: 0,
    minimumOrder: 500000,
  };
  const p = computePricing([{ unitPrice: 600000, quantity: 1 }], c);
  assert.equal(p.shippingFee, 0);
  assert.equal(p.discount, 0);
  assert.equal(p.total, 600000);
});

test('kiểm tra mã: khóa / hạn / lượt dùng / đơn tối thiểu', () => {
  const now = new Date('2026-06-01T00:00:00Z');
  assert.equal(validateCoupon(base, 2000000, now), null);
  assert.match(validateCoupon({ ...base, isActive: false }, 2e6, now)!, /khóa/);
  assert.match(
    validateCoupon({ ...base, expiresAt: new Date('2026-05-01') }, 2e6, now)!,
    /hết hạn/,
  );
  assert.match(
    validateCoupon({ ...base, startAt: new Date('2026-07-01') }, 2e6, now)!,
    /chưa đến/,
  );
  assert.match(
    validateCoupon({ ...base, usageLimit: 5, usedCount: 5 }, 2e6, now)!,
    /hết lượt/,
  );
  assert.match(validateCoupon(base, 500000, now)!, /tối thiểu/);
});

test('luồng chuyển trạng thái hợp lệ', () => {
  assert.ok(canTransition('pending', 'confirmed'));
  assert.ok(canTransition('confirmed', 'shipping'));
  assert.ok(canTransition('shipping', 'delivered'));
  assert.ok(canTransition('pending', 'cancelled'));
  assert.ok(!canTransition('pending', 'delivered')); // không nhảy cóc
  assert.ok(!canTransition('delivered', 'cancelled'));
  assert.ok(!canTransition('cancelled', 'confirmed'));
  assert.ok(!canTransition('shipping', 'pending'));
});

test('điều kiện hủy của khách hàng', () => {
  const created = new Date('2026-06-01T00:00:00Z');
  const in1h = new Date('2026-06-01T01:00:00Z');
  const in25h = new Date('2026-06-02T01:00:00Z');
  assert.equal(customerCancelBlockedReason('pending', created, in25h), null);
  assert.equal(customerCancelBlockedReason('confirmed', created, in1h), null);
  assert.ok(customerCancelBlockedReason('confirmed', created, in25h));
  assert.ok(customerCancelBlockedReason('shipping', created, in1h));
  assert.ok(customerCancelBlockedReason('delivered', created, in1h));
  assert.ok(customerCancelBlockedReason('cancelled', created, in1h));
});

test('điều kiện hủy của admin', () => {
  assert.equal(staffCancelBlockedReason('shipping'), null);
  assert.ok(staffCancelBlockedReason('delivered'));
  assert.ok(staffCancelBlockedReason('cancelled'));
});

test('slugify bỏ dấu tiếng Việt', () => {
  assert.equal(slugify("Giày Nike Air Force 1 '07"), 'giay-nike-air-force-1-07');
});
