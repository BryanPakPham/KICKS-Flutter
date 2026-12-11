#!/usr/bin/env node
// =====================================================================
// TẠO SUPER ADMIN ĐẦU TIÊN (chạy trên máy tin cậy với Admin SDK).
// Đây chính là "initializeSuperAdmin": cố ý KHÔNG làm thành Cloud Function
// gọi được từ ngoài để không ai có thể tự nâng quyền.
//
//   node create-super-admin.js --email you@example.com
//   node create-super-admin.js --email you@example.com --password "MatKhau@123" --name "Tên"   # tạo tài khoản mới nếu chưa có
//   node create-super-admin.js --email you@example.com --force   # cho phép tạo thêm Super Admin khi đã có
// =====================================================================
const { admin, parseArgs } = require('./_init');

const args = parseArgs(process.argv);
const email = typeof args.email === 'string' ? args.email.trim().toLowerCase() : '';
if (!email) {
  console.error('Thiếu --email');
  process.exit(1);
}

async function main() {
  const auth = admin.auth();
  const db = admin.firestore();

  // Chặn tạo thêm Super Admin nếu đã có (trừ khi --force)
  const existing = await db.collection('users').where('role', '==', 'super_admin').limit(1).get();
  if (!existing.empty && !args.force) {
    const d = existing.docs[0];
    console.error(`Đã có Super Admin (${d.data().email || d.id}). Thêm --force nếu thật sự muốn tạo thêm.`);
    process.exit(1);
  }

  let user;
  try {
    user = await auth.getUserByEmail(email);
    console.log(`Tìm thấy tài khoản: ${user.uid}`);
  } catch (e) {
    if (e.code !== 'auth/user-not-found') throw e;
    if (!args.password || args.password === true) {
      console.error('Tài khoản chưa tồn tại. Hãy đăng ký trong app trước, hoặc truyền --password để tạo mới.');
      process.exit(1);
    }
    user = await auth.createUser({
      email,
      password: String(args.password),
      displayName: typeof args.name === 'string' ? args.name : 'Super Admin',
      emailVerified: true,
    });
    console.log(`Đã tạo tài khoản mới: ${user.uid}`);
  }

  const claims = { ...(user.customClaims || {}), role: 'super_admin', active: true };
  await auth.setCustomUserClaims(user.uid, claims);

  const batch = db.batch();
  batch.set(
    db.collection('users').doc(user.uid),
    {
      email: user.email,
      fullName: user.displayName || 'Super Admin',
      role: 'super_admin',
      isActive: true,
      roleUpdatedAt: admin.firestore.FieldValue.serverTimestamp(),
      roleUpdatedBy: 'create-super-admin-script',
    },
    { merge: true },
  );
  batch.set(db.collection('audit_logs').doc(), {
    actorUid: 'system',
    actorEmail: '',
    actorRole: 'system',
    action: 'init_super_admin',
    targetType: 'user',
    targetId: user.uid,
    oldValue: null,
    newValue: { role: 'super_admin', email: user.email },
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  await batch.commit();

  console.log(`\n✔ ${email} đã là SUPER ADMIN.`);
  console.log('Hãy ĐĂNG XUẤT rồi ĐĂNG NHẬP LẠI trên Admin Web để nhận quyền mới.');
}

main().then(() => process.exit(0)).catch((e) => { console.error(e); process.exit(1); });
