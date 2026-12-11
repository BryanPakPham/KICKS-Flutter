import {getApps, initializeApp} from 'firebase-admin/app';

// Khởi tạo Admin SDK đúng một lần.
// Các module khác chỉ cần: import './admin';
if (getApps().length === 0) {
  initializeApp();
}
