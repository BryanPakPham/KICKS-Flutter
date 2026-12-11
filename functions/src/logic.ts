// =====================================================================
// LOGIC THUẦN (không gọi Firebase) - dễ kiểm thử.
// Các hằng số và công thức phải KHỚP với app Flutter
// (lib/utils/pricing.dart, lib/Models/order.dart, lib/Models/cart_item.dart).
// =====================================================================

export const SHIPPING_FEE = 30000;
export const FREE_SHIPPING_THRESHOLD = 2000000;
export const MAX_QTY_PER_LINE = 10;
export const MAX_LINES = 20;
export const CANCEL_WINDOW_HOURS = 24;

export type OrderStatus =
  | 'pending'
  | 'confirmed'
  | 'shipping'
  | 'delivered'
  | 'cancelled';

export const ORDER_STATUSES: OrderStatus[] = [
  'pending',
  'confirmed',
  'shipping',
  'delivered',
  'cancelled',
];

export type PaymentMethod = 'cod' | 'bank_transfer' | 'e_wallet';
export const PAYMENT_METHODS: PaymentMethod[] = [
  'cod',
  'bank_transfer',
  'e_wallet',
];

export type DiscountType = 'percent' | 'fixed' | 'freeShipping';

// ---------- Khóa ổn định (giống CartItem.buildId bên Flutter) ----------

export function sanitizeKey(raw: string): string {
  return raw.replace(/[^A-Za-z0-9_-]/g, '-');
}

// ID của document variants/{variantId} = màu + size
export function variantId(color: string, size: string): string {
  return sanitizeKey(`${color}_${size}`);
}

// ID dòng giỏ hàng = productId + màu + size
export function cartItemId(
  productId: number,
  color: string,
  size: string,
): string {
  return sanitizeKey(`${productId}_${color}_${size}`);
}

// ---------- Mã giảm giá ----------

export interface CouponData {
  code: string;
  description?: string;
  discountType: DiscountType;
  discountValue: number;
  minimumOrder: number;
  maximumDiscount?: number | null;
  usageLimit: number; // 0 = không giới hạn
  usedCount: number;
  startAt?: Date | null;
  expiresAt?: Date | null;
  isActive: boolean;
}

export function formatVnd(value: number): string {
  const n = Math.round(value).toString();
  return n.replace(/\B(?=(\d{3})+(?!\d))/g, '.') + ' ₫';
}

// Trả về null nếu hợp lệ, ngược lại trả về lý do.
export function validateCoupon(
  coupon: CouponData,
  subtotal: number,
  now: Date,
): string | null {
  if (!coupon.isActive) return 'Mã giảm giá đã bị khóa';
  if (coupon.startAt && now.getTime() < coupon.startAt.getTime()) {
    return 'Mã giảm giá chưa đến thời gian áp dụng';
  }
  if (coupon.expiresAt && now.getTime() > coupon.expiresAt.getTime()) {
    return 'Mã giảm giá đã hết hạn';
  }
  if (coupon.usageLimit > 0 && coupon.usedCount >= coupon.usageLimit) {
    return 'Mã giảm giá đã hết lượt sử dụng';
  }
  if (subtotal < coupon.minimumOrder) {
    return (
      `Đơn hàng tối thiểu ${formatVnd(coupon.minimumOrder)} ` +
      `để dùng mã ${coupon.code}`
    );
  }
  return null;
}

export function couponDiscount(coupon: CouponData, subtotal: number): number {
  switch (coupon.discountType) {
    case 'percent': {
      const raw = (subtotal * coupon.discountValue) / 100;
      const cap = coupon.maximumDiscount ?? 0;
      const capped = cap > 0 && raw > cap ? cap : raw;
      return Math.round(capped);
    }
    case 'fixed':
      return Math.min(coupon.discountValue, subtotal);
    case 'freeShipping':
      return 0;
  }
}

// ---------- Tính tiền ----------

export interface PricingLine {
  unitPrice: number;
  quantity: number;
}

export interface Pricing {
  subtotal: number;
  shippingFee: number;
  discount: number;
  total: number;
  couponCode: string | null;
}

// coupon đã được kiểm tra hợp lệ trước khi truyền vào.
export function computePricing(
  lines: PricingLine[],
  coupon: CouponData | null,
): Pricing {
  const subtotal = lines.reduce((s, l) => s + l.unitPrice * l.quantity, 0);

  let shippingFee = 0;
  if (lines.length > 0 && subtotal < FREE_SHIPPING_THRESHOLD) {
    shippingFee = SHIPPING_FEE;
  }
  if (coupon && coupon.discountType === 'freeShipping') {
    shippingFee = 0;
  }

  const discount = coupon ? couponDiscount(coupon, subtotal) : 0;
  const total = Math.max(0, subtotal + shippingFee - discount);

  return {
    subtotal,
    shippingFee,
    discount,
    total,
    couponCode: coupon ? coupon.code : null,
  };
}

// ---------- Trạng thái đơn hàng ----------

const TRANSITIONS: Record<OrderStatus, OrderStatus[]> = {
  pending: ['confirmed', 'cancelled'],
  confirmed: ['shipping', 'cancelled'],
  shipping: ['delivered', 'cancelled'],
  delivered: [],
  cancelled: [],
};

export function canTransition(from: OrderStatus, to: OrderStatus): boolean {
  return TRANSITIONS[from].includes(to);
}

// Điều kiện hủy của KHÁCH HÀNG (trả về lý do bị chặn, null = được hủy)
//  - Chờ xác nhận: luôn được hủy
//  - Đã xác nhận: chỉ trong CANCEL_WINDOW_HOURS giờ kể từ lúc đặt
//  - Đang giao / Đã giao / Đã hủy: không được hủy
export function customerCancelBlockedReason(
  status: OrderStatus,
  createdAt: Date,
  now: Date,
): string | null {
  switch (status) {
    case 'pending':
      return null;
    case 'confirmed': {
      const deadline =
        createdAt.getTime() + CANCEL_WINDOW_HOURS * 3600 * 1000;
      if (now.getTime() > deadline) {
        return (
          `Đơn đã xác nhận chỉ được hủy trong ` +
          `${CANCEL_WINDOW_HOURS} giờ kể từ khi đặt hàng.`
        );
      }
      return null;
    }
    case 'shipping':
      return 'Đơn hàng đang được giao nên không thể hủy.';
    case 'delivered':
      return 'Đơn hàng đã giao nên không thể hủy.';
    case 'cancelled':
      return 'Đơn hàng đã được hủy trước đó.';
  }
}

// Điều kiện hủy của ADMIN: được hủy khi chưa giao thành công.
export function staffCancelBlockedReason(status: OrderStatus): string | null {
  if (status === 'delivered') return 'Đơn hàng đã giao nên không thể hủy.';
  if (status === 'cancelled') return 'Đơn hàng đã được hủy trước đó.';
  return null;
}

// ---------- Tiện ích ----------

export function slugify(input: string): string {
  return input
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
}
