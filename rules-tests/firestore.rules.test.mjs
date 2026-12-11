// Chạy: cd rules-tests && npm install && npm test
// Cần: Firebase CLI + Java (Firebase Emulator Suite) - xem docs/HUONG_DAN_04.
import test, { before, after } from 'node:test';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

const here = path.dirname(fileURLToPath(import.meta.url));
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-kicks',
    firestore: {
      rules: fs.readFileSync(path.join(here, '..', 'firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });

  // Dữ liệu mẫu (bỏ qua rules)
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await db.doc('users/customerA').set({ fullName: 'A', email: 'a@x.com', phoneNumber: '' });
    await db.doc('users/customerB').set({ fullName: 'B', email: 'b@x.com', phoneNumber: '' });
    await db.doc('users/admin1').set({ role: 'admin', isActive: true, email: 'ad@x.com' });
    await db.doc('users/super1').set({ role: 'super_admin', isActive: true, email: 'su@x.com' });
    await db.doc('users/revoked1').set({ role: 'customer', isActive: true, email: 'rv@x.com' });
    await db.doc('users/customerA/orders/o1').set({ status: 'pending', total: 100 });
    await db.doc('users/customerB/orders/o2').set({ status: 'pending', total: 200 });
    await db.doc('products/1').set({ name: 'Active', isActive: true });
    await db.doc('products/2').set({ name: 'Hidden', isActive: false });
    await db.doc('products/1/variants/Black_42').set({ stock: 5 });
    await db.doc('coupons/KICKS10').set({ code: 'KICKS10', isActive: true });
    await db.doc('coupons/OLD').set({ code: 'OLD', isActive: false });
    await db.doc('audit_logs/l1').set({ action: 'x' });
  });
});

after(async () => {
  await env.cleanup();
});

const customer = (uid) => env.authenticatedContext(uid).firestore();
const staff = (uid, role) =>
  env.authenticatedContext(uid, { role, active: true }).firestore();

// ---------- Hồ sơ / role ----------
test('Customer đọc và sửa tên hồ sơ của mình', async () => {
  const db = customer('customerA');
  await assertSucceeds(db.doc('users/customerA').get());
  await assertSucceeds(db.doc('users/customerA').update({ fullName: 'Mới' }));
});

test('Customer KHÔNG tự sửa role / isActive', async () => {
  const db = customer('customerA');
  await assertFails(db.doc('users/customerA').update({ role: 'admin' }));
  await assertFails(db.doc('users/customerA').update({ isActive: false }));
});

test('Customer KHÔNG tự tạo hồ sơ có role admin', async () => {
  const db = customer('newUser');
  await assertFails(
    db.doc('users/newUser').set({ fullName: 'X', email: 'x@x.com', role: 'admin' }),
  );
  await assertSucceeds(
    db.doc('users/newUser').set({ fullName: 'X', email: 'x@x.com', phoneNumber: '' }),
  );
});

test('Customer KHÔNG đọc hồ sơ người khác', async () => {
  await assertFails(customer('customerA').doc('users/customerB').get());
});

// ---------- Đơn hàng ----------
test('Customer đọc đơn của mình, KHÔNG đọc đơn người khác', async () => {
  const db = customer('customerA');
  await assertSucceeds(db.doc('users/customerA/orders/o1').get());
  await assertFails(db.doc('users/customerB/orders/o2').get());
});

test('Customer KHÔNG ghi / đổi trạng thái đơn', async () => {
  const db = customer('customerA');
  await assertFails(db.doc('users/customerA/orders/o1').update({ status: 'delivered' }));
  await assertFails(db.doc('users/customerA/orders/new').set({ status: 'pending' }));
});

test('Admin đọc toàn bộ đơn qua collectionGroup', async () => {
  await assertSucceeds(staff('admin1', 'admin').collectionGroup('orders').get());
});

test('Customer KHÔNG đọc collectionGroup orders', async () => {
  await assertFails(customer('customerA').collectionGroup('orders').get());
});

test('Admin KHÔNG ghi trực tiếp đơn (phải qua Cloud Functions)', async () => {
  await assertFails(
    staff('admin1', 'admin').doc('users/customerA/orders/o1').update({ status: 'delivered' }),
  );
});

test('Quyền bị thu hồi (claim còn nhưng hồ sơ đã là customer) bị chặn ngay', async () => {
  await assertFails(staff('revoked1', 'admin').collectionGroup('orders').get());
});

// ---------- Sản phẩm / kho / mã giảm giá ----------
test('Khách (chưa đăng nhập) chỉ đọc sản phẩm đang bán', async () => {
  const db = env.unauthenticatedContext().firestore();
  await assertSucceeds(db.collection('products').where('isActive', '==', true).get());
  await assertFails(db.doc('products/2').get());
  await assertFails(db.collection('products').get());
});

test('Admin đọc cả sản phẩm đang ẩn, nhưng KHÔNG ghi trực tiếp', async () => {
  const db = staff('admin1', 'admin');
  await assertSucceeds(db.doc('products/2').get());
  await assertFails(db.doc('products/1').update({ price: 1 }));
  await assertFails(db.doc('products/1/variants/Black_42').update({ stock: 999 }));
});

test('Customer KHÔNG ghi sản phẩm / tồn kho / mã giảm giá', async () => {
  const db = customer('customerA');
  await assertFails(db.doc('products/1').update({ price: 1 }));
  await assertFails(db.doc('products/1/variants/Black_42').update({ stock: 999 }));
  await assertFails(db.doc('coupons/KICKS10').update({ usedCount: 0 }));
});

test('Customer chỉ đọc mã giảm giá đang hoạt động', async () => {
  const db = customer('customerA');
  await assertSucceeds(db.doc('coupons/KICKS10').get());
  await assertFails(db.doc('coupons/OLD').get());
});

// ---------- Audit / nhân sự ----------
test('audit_logs: chỉ Super Admin đọc, không ai ghi từ client', async () => {
  await assertSucceeds(staff('super1', 'super_admin').doc('audit_logs/l1').get());
  await assertFails(staff('admin1', 'admin').doc('audit_logs/l1').get());
  await assertFails(customer('customerA').doc('audit_logs/l1').get());
  await assertFails(staff('super1', 'super_admin').doc('audit_logs/l2').set({ action: 'y' }));
});

test('Admin KHÔNG tự đổi role của mình / người khác trong Firestore', async () => {
  const db = staff('admin1', 'admin');
  await assertFails(db.doc('users/admin1').update({ role: 'super_admin' }));
  await assertFails(db.doc('users/customerA').update({ role: 'admin' }));
});

test('Admin đọc danh sách người dùng; Customer thì không', async () => {
  await assertSucceeds(staff('admin1', 'admin').collection('users').get());
  await assertFails(customer('customerA').collection('users').get());
});

test('Không đọc dữ liệu riêng tư khi chưa đăng nhập', async () => {
  const db = env.unauthenticatedContext().firestore();
  await assertFails(db.doc('users/customerA').get());
  await assertFails(db.doc('users/customerA/orders/o1').get());
});

test('Admin KHÔNG đọc giỏ hàng / địa chỉ / wishlist của khách', async () => {
  const db = staff('admin1', 'admin');
  await assertFails(db.collection('users/customerA/cart').get());
  await assertFails(db.collection('users/customerA/addresses').get());
  await assertFails(db.collection('users/customerA/wishlist').get());
});
