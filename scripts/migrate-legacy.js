#!/usr/bin/env node
// =====================================================================
// MIGRATION DỮ LIỆU CŨ (không xóa, không di chuyển đơn hàng cũ)
//  1. Mọi tài khoản Auth đều có users/{uid}; bổ sung role='customer', isActive=true
//     cho hồ sơ cũ chưa có (KHÔNG đụng vào role đã cấp bởi claims).
//  2. Đơn hàng cũ users/{uid}/orders/*: thêm userId (để Admin dùng collectionGroup).
//     Đơn cũ KHÔNG có stockDeducted nên khi hủy sẽ không hoàn kho (đúng, vì chưa từng trừ).
// Chạy nhiều lần vẫn an toàn.
//
//   node migrate-legacy.js --dry-run
//   node migrate-legacy.js
// =====================================================================
const { admin, parseArgs } = require('./_init');

const args = parseArgs(process.argv);
const DRY = !!args['dry-run'];
const db = admin.firestore();

async function main() {
  const auth = admin.auth();
  let usersCreated = 0, usersPatched = 0, usersOk = 0;
  const emailByUid = new Map();

  let pageToken;
  do {
    const page = await auth.listUsers(1000, pageToken);
    for (const u of page.users) {
      emailByUid.set(u.uid, u.email || '');
      const claimRole = (u.customClaims && u.customClaims.role) || 'customer';
      const ref = db.collection('users').doc(u.uid);
      const snap = await ref.get();

      if (!snap.exists) {
        console.log(`+ Tạo hồ sơ cho ${u.email || u.uid}`);
        if (!DRY) {
          await ref.set({
            fullName: u.displayName || '',
            email: u.email || '',
            phoneNumber: '',
            role: claimRole,
            isActive: true,
            createdAt: u.metadata.creationTime
              ? admin.firestore.Timestamp.fromDate(new Date(u.metadata.creationTime))
              : admin.firestore.FieldValue.serverTimestamp(),
          });
        }
        usersCreated++;
      } else {
        const d = snap.data();
        const patch = {};
        if (!d.role) patch.role = claimRole;
        if (d.isActive === undefined) patch.isActive = true;
        if (!d.email && u.email) patch.email = u.email;
        if (Object.keys(patch).length > 0) {
          console.log(`~ Bổ sung ${Object.keys(patch).join(', ')} cho ${u.email || u.uid}`);
          if (!DRY) await ref.set(patch, { merge: true });
          usersPatched++;
        } else usersOk++;
      }
    }
    pageToken = page.pageToken;
  } while (pageToken);

  // Đơn hàng cũ
  let ordersPatched = 0, ordersOk = 0;
  const orders = await db.collectionGroup('orders').get();
  for (const doc of orders.docs) {
    const uid = doc.ref.parent.parent.id;
    const d = doc.data();
    const patch = {};
    if (!d.userId) patch.userId = uid;
    if (!d.customerEmail && emailByUid.get(uid)) patch.customerEmail = emailByUid.get(uid);
    if (Object.keys(patch).length > 0) {
      console.log(`~ Đơn ${d.code || doc.id}: bổ sung ${Object.keys(patch).join(', ')}`);
      if (!DRY) await doc.ref.set(patch, { merge: true });
      ordersPatched++;
    } else ordersOk++;
  }

  console.log('\n===== KẾT QUẢ =====' + (DRY ? ' (DRY RUN - chưa ghi gì)' : ''));
  console.log(`Hồ sơ: tạo ${usersCreated}, bổ sung ${usersPatched}, đã đủ ${usersOk}`);
  console.log(`Đơn hàng: bổ sung ${ordersPatched}, đã đủ ${ordersOk}`);
}

main().then(() => process.exit(0)).catch((e) => { console.error(e); process.exit(1); });
