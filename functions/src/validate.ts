import {HttpsError} from 'firebase-functions/v2/https';

// Các hàm đọc & kiểm tra dữ liệu đầu vào từ client.
// Không bao giờ tin dữ liệu client gửi lên.

export function asObject(
  value: unknown,
  name: string,
): Record<string, unknown> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    throw new HttpsError('invalid-argument', `${name} không hợp lệ`);
  }
  return value as Record<string, unknown>;
}

export function asArray(value: unknown, name: string, max: number): unknown[] {
  if (!Array.isArray(value)) {
    throw new HttpsError('invalid-argument', `${name} phải là danh sách`);
  }
  if (value.length > max) {
    throw new HttpsError(
      'invalid-argument',
      `${name} tối đa ${max} phần tử`,
    );
  }
  return value;
}

export function asString(
  value: unknown,
  name: string,
  opts: {min?: number; max?: number; optional?: boolean} = {},
): string {
  const {min = 1, max = 500, optional = false} = opts;
  if (value === undefined || value === null || value === '') {
    if (optional) return '';
    throw new HttpsError('invalid-argument', `${name} không được để trống`);
  }
  if (typeof value !== 'string') {
    throw new HttpsError('invalid-argument', `${name} phải là chuỗi`);
  }
  const text = value.trim();
  if (text.length < min && !(optional && text.length === 0)) {
    throw new HttpsError('invalid-argument', `${name} quá ngắn`);
  }
  if (text.length > max) {
    throw new HttpsError('invalid-argument', `${name} quá dài (tối đa ${max})`);
  }
  return text;
}

export function asInt(
  value: unknown,
  name: string,
  opts: {min?: number; max?: number} = {},
): number {
  const {min = 0, max = 1_000_000_000} = opts;
  if (typeof value !== 'number' || !Number.isInteger(value)) {
    throw new HttpsError('invalid-argument', `${name} phải là số nguyên`);
  }
  if (value < min || value > max) {
    throw new HttpsError(
      'invalid-argument',
      `${name} phải trong khoảng ${min} - ${max}`,
    );
  }
  return value;
}

export function asNumber(
  value: unknown,
  name: string,
  opts: {min?: number; max?: number} = {},
): number {
  const {min = 0, max = 1_000_000_000} = opts;
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    throw new HttpsError('invalid-argument', `${name} phải là số`);
  }
  if (value < min || value > max) {
    throw new HttpsError(
      'invalid-argument',
      `${name} phải trong khoảng ${min} - ${max}`,
    );
  }
  return value;
}

export function asBool(value: unknown, name: string): boolean {
  if (typeof value !== 'boolean') {
    throw new HttpsError('invalid-argument', `${name} phải là true/false`);
  }
  return value;
}

export function asOptionalDate(value: unknown, name: string): Date | null {
  if (value === undefined || value === null || value === '') return null;
  if (typeof value !== 'string') {
    throw new HttpsError('invalid-argument', `${name} phải là chuỗi ISO`);
  }
  const d = new Date(value);
  if (Number.isNaN(d.getTime())) {
    throw new HttpsError('invalid-argument', `${name} không phải ngày hợp lệ`);
  }
  return d;
}

export function normalizeEmail(value: unknown): string {
  const email = asString(value, 'Email', {max: 254}).toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw new HttpsError('invalid-argument', 'Email không hợp lệ');
  }
  return email;
}
