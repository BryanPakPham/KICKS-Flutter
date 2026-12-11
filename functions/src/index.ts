import './admin';
import {setGlobalOptions} from 'firebase-functions/v2';

// Vùng triển khai. Nếu đổi vùng, nhớ đổi cả bên Flutter:
// FirebaseFunctions.instanceFor(region: '...')
setGlobalOptions({region: 'us-central1', maxInstances: 10});

// Đơn hàng
export {createOrder, cancelOrder, updateOrderStatus} from './orders';

// Sản phẩm, tồn kho, danh mục, mã giảm giá
export {
  upsertProduct,
  updateInventory,
  upsertCategory,
  deleteCategory,
  upsertCoupon,
} from './catalog';

// Nhân sự & phân quyền (Super Admin)
export {
  grantAdmin,
  revokeAdmin,
  setStaffActive,
  lookupUserByEmail,
} from './staff';
