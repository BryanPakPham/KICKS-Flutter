import './admin';
import {FieldValue, getFirestore} from 'firebase-admin/firestore';
import {getAuth} from 'firebase-admin/auth';
import {HttpsError, onCall} from 'firebase-functions/v2/https';
import {auditData, newAuditRef} from './audit';
import {requireSuperAdmin} from './auth';
import {asBool, asObject, asString, normalizeEmail} from './validate';

type Claims = Record<string, unknown>;

// =====================================================================
// QUẢN LÝ NHÂN SỰ - CHỈ SUPER ADMIN
//  - Vai trò lưu ở Custom Claims (nguồn chính) và phản chiếu vào users/{uid}.role
//  - Không có API nào cấp "super_admin": chỉ script tin cậy mới tạo được
//    => không thể mất Super Admin cuối cùng qua API.
// =====================================================================

// Tìm tài khoản theo email để xem trước khi cấp quyền
export const lookupUserByEmail = onCall(async (request) => {
  await requireSuperAdmin(request);
  const data = asObject(request.data, 'Dữ liệu');
  const email = normalizeEmail(data['email']);

  try {
    const user = await getAuth().getUserByEmail(email);
    const claims = (user.customClaims ?? {}) as Claims;
    return {
      found: true,
      uid: user.uid,
      email: user.email ?? email,
      displayName: user.displayName ?? '',
      disabled: user.disabled,
      role: (claims['role'] as string | undefined) ?? 'customer',
      active: claims['active'] !== false,
    };
  } catch (e) {
    if ((e as {code?: string}).code === 'auth/user-not-found') {
      return {found: false};
    }
    throw new HttpsError('internal', 'Không thể tra cứu tài khoản');
  }
});

export const grantAdmin = onCall(async (request) => {
  const caller = await requireSuperAdmin(request);
  const data = asObject(request.data, 'Dữ liệu');
  const email = normalizeEmail(data['email']);

  const auth = getAuth();
  let target;
  try {
    target = await auth.getUserByEmail(email);
  } catch {
    throw new HttpsError(
      'not-found',
      'Không tìm thấy tài khoản. Khách hàng cần đăng ký trước.',
    );
  }

  if (target.uid === caller.uid) {
    throw new HttpsError('failed-precondition', 'Không thể tự thay đổi quyền của chính mình');
  }
  if (target.disabled) {
    throw new HttpsError('failed-precondition', 'Tài khoản này đang bị vô hiệu hóa');
  }

  const claims = (target.customClaims ?? {}) as Claims;
  if (claims['role'] === 'super_admin') {
    throw new HttpsError('failed-precondition', 'Không thể thay đổi quyền của Super Admin');
  }
  const wasAdmin = claims['role'] === 'admin';

  await auth.setCustomUserClaims(target.uid, {
    ...claims,
    role: 'admin',
    active: true,
  });

  const db = getFirestore();
  const userRef = db.collection('users').doc(target.uid);
  const batch = db.batch();
  batch.set(
    userRef,
    {
      email: target.email ?? email,
      role: 'admin',
      isActive: true,
      roleUpdatedAt: FieldValue.serverTimestamp(),
      roleUpdatedBy: caller.uid,
    },
    {merge: true},
  );
  if (!wasAdmin) {
    batch.set(
      newAuditRef(),
      auditData(caller, {
        action: 'grant_admin',
        targetType: 'user',
        targetId: target.uid,
        oldValue: {role: (claims['role'] as string | undefined) ?? 'customer'},
        newValue: {role: 'admin', email},
      }),
    );
  }
  await batch.commit();

  return {
    ok: true,
    uid: target.uid,
    alreadyAdmin: wasAdmin,
    message: 'Người dùng cần đăng nhập lại để nhận quyền mới',
  };
});

export const revokeAdmin = onCall(async (request) => {
  const caller = await requireSuperAdmin(request);
  const data = asObject(request.data, 'Dữ liệu');
  const uid = asString(data['uid'], 'uid', {max: 128});

  if (uid === caller.uid) {
    throw new HttpsError('failed-precondition', 'Không thể tự thu hồi quyền của chính mình');
  }

  const auth = getAuth();
  let target;
  try {
    target = await auth.getUser(uid);
  } catch {
    throw new HttpsError('not-found', 'Không tìm thấy tài khoản');
  }

  const claims = {...((target.customClaims ?? {}) as Claims)};
  if (claims['role'] === 'super_admin') {
    throw new HttpsError('failed-precondition', 'Không thể thu hồi quyền Super Admin');
  }
  const wasAdmin = claims['role'] === 'admin';

  delete claims['role'];
  delete claims['active'];
  await auth.setCustomUserClaims(uid, claims);
  // Buộc đăng nhập lại: token cũ không refresh được nữa
  await auth.revokeRefreshTokens(uid);

  const db = getFirestore();
  const batch = db.batch();
  batch.set(
    db.collection('users').doc(uid),
    {
      role: 'customer',
      isActive: true,
      roleUpdatedAt: FieldValue.serverTimestamp(),
      roleUpdatedBy: caller.uid,
    },
    {merge: true},
  );
  if (wasAdmin) {
    batch.set(
      newAuditRef(),
      auditData(caller, {
        action: 'revoke_admin',
        targetType: 'user',
        targetId: uid,
        oldValue: {role: 'admin'},
        newValue: {role: 'customer', email: target.email ?? ''},
      }),
    );
  }
  await batch.commit();

  return {ok: true, wasAdmin};
});

// Tạm khóa / mở khóa quyền quản trị của một Admin (không xóa quyền)
export const setStaffActive = onCall(async (request) => {
  const caller = await requireSuperAdmin(request);
  const data = asObject(request.data, 'Dữ liệu');
  const uid = asString(data['uid'], 'uid', {max: 128});
  const active = asBool(data['active'], 'active');

  if (uid === caller.uid) {
    throw new HttpsError('failed-precondition', 'Không thể tự khóa chính mình');
  }

  const auth = getAuth();
  const target = await auth.getUser(uid).catch(() => {
    throw new HttpsError('not-found', 'Không tìm thấy tài khoản');
  });
  const claims = (target.customClaims ?? {}) as Claims;
  if (claims['role'] !== 'admin') {
    throw new HttpsError(
      'failed-precondition',
      'Chỉ khóa / mở khóa được tài khoản Admin',
    );
  }

  await auth.setCustomUserClaims(uid, {...claims, active});
  if (!active) await auth.revokeRefreshTokens(uid);

  const db = getFirestore();
  const batch = db.batch();
  batch.set(
    db.collection('users').doc(uid),
    {
      isActive: active,
      roleUpdatedAt: FieldValue.serverTimestamp(),
      roleUpdatedBy: caller.uid,
    },
    {merge: true},
  );
  batch.set(
    newAuditRef(),
    auditData(caller, {
      action: active ? 'activate_admin' : 'suspend_admin',
      targetType: 'user',
      targetId: uid,
      oldValue: {active: !active},
      newValue: {active},
    }),
  );
  await batch.commit();

  return {ok: true};
});
