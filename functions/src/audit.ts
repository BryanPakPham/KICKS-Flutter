import './admin';
import {FieldValue, getFirestore} from 'firebase-admin/firestore';
import {Caller} from './auth';

export interface AuditEntry {
  action: string;
  targetType: string;
  targetId: string;
  oldValue?: unknown;
  newValue?: unknown;
}

// Dữ liệu một dòng audit_logs. Dùng chung cho transaction hoặc ghi lẻ.
export function auditData(actor: Caller | null, entry: AuditEntry) {
  return {
    actorUid: actor?.uid ?? 'system',
    actorEmail: actor?.email ?? '',
    actorRole: actor?.role ?? 'system',
    action: entry.action,
    targetType: entry.targetType,
    targetId: entry.targetId,
    oldValue: entry.oldValue ?? null,
    newValue: entry.newValue ?? null,
    createdAt: FieldValue.serverTimestamp(),
  };
}

export function newAuditRef() {
  return getFirestore().collection('audit_logs').doc();
}

export async function writeAudit(
  actor: Caller | null,
  entry: AuditEntry,
): Promise<void> {
  await newAuditRef().set(auditData(actor, entry));
}
