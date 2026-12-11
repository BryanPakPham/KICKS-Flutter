import './admin';
import {getFirestore} from 'firebase-admin/firestore';
import {CallableRequest, HttpsError} from 'firebase-functions/v2/https';

export type Role = 'customer' | 'admin' | 'super_admin';

export interface Caller {
  uid: string;
  email: string;
  role: Role;
}

export function requireAuth(request: CallableRequest): string {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Vui lòng đăng nhập');
  }
  return request.auth.uid;
}

// Xác minh nhân viên (Admin hoặc Super Admin).
// Kiểm tra 2 lớp:
//  1) Custom Claims trong ID token (role, active)
//  2) Hồ sơ users/{uid} (do Cloud Functions ghi) còn khớp quyền.
// Lớp 2 giúp thu hồi quyền có hiệu lực NGAY, không phải chờ token hết hạn.
export async function requireStaff(request: CallableRequest): Promise<Caller> {
  const uid = requireAuth(request);
  const token = request.auth!.token as Record<string, unknown>;
  const role = token['role'];

  if (role !== 'admin' && role !== 'super_admin') {
    throw new HttpsError('permission-denied', 'Bạn không có quyền quản trị');
  }
  if (token['active'] === false) {
    throw new HttpsError('permission-denied', 'Tài khoản quản trị đã bị khóa');
  }

  const snap = await getFirestore().collection('users').doc(uid).get();
  const data = snap.data();
  if (!snap.exists || data?.['role'] !== role || data?.['isActive'] === false) {
    throw new HttpsError(
      'permission-denied',
      'Quyền quản trị đã bị thu hồi hoặc tạm khóa',
    );
  }

  return {uid, email: (token['email'] as string | undefined) ?? '', role};
}

export async function requireSuperAdmin(
  request: CallableRequest,
): Promise<Caller> {
  const caller = await requireStaff(request);
  if (caller.role !== 'super_admin') {
    throw new HttpsError(
      'permission-denied',
      'Chỉ Super Admin được thực hiện thao tác này',
    );
  }
  return caller;
}
