# Hướng dẫn 04 - Triển khai Cloud Functions và Firestore Rules

## 1. Cloud Functions
```
cd functions
npm install
npm run build        # biên dịch TypeScript, phải không có lỗi
npm test             # chạy 10 unit test của logic nghiệp vụ
cd ..
firebase deploy --only functions
```
Kiểm tra: Firebase Console → Functions → thấy 12 hàm (createOrder, cancelOrder, updateOrderStatus, updateInventory, upsertProduct, upsertCategory, deleteCategory, upsertCoupon, lookupUserByEmail, grantAdmin, revokeAdmin, setStaffActive).

### Quy tắc nghiệp vụ đã cài trong Functions
- **Giá** luôn lấy từ Firestore, không tin giá client gửi.
- **Tồn kho**: kiểm tra và trừ trong **một transaction** → hai người mua cùng lúc không thể vượt tồn.
- **Thời điểm trừ kho**: ngay khi đặt hàng thành công (giữ chỗ).
- **Hoàn kho**: khi đơn bị hủy hợp lệ, **đúng một lần** (cờ `stockRestored`); hủy lặp lại trả về "đã hủy", không hoàn thêm. Mã giảm giá cũng được trả lại lượt dùng đúng một lần.
- **Chống đặt trùng**: mỗi lần thanh toán có `requestId`; gọi lại cùng `requestId` trả về đơn cũ.
- **Luồng trạng thái** (Admin): chờ xác nhận → đã xác nhận → đang giao → đã giao. Không nhảy cóc, không lùi. Admin được hủy khi chưa giao thành công.
- **Hủy đơn của khách**: chờ xác nhận → được hủy; đã xác nhận → chỉ trong 24 giờ (`CANCEL_WINDOW_HOURS`); đang giao / đã giao → không.
- **Phân quyền**: mỗi hàm kiểm tra Custom Claims **và** đối chiếu hồ sơ `users/{uid}` → thu hồi quyền có hiệu lực ngay.
- **Super Admin**: không thể tự đổi quyền của mình; không có hàm nào cấp `super_admin`; không thể thu hồi Super Admin → không thể mất Super Admin cuối cùng qua API.
- Mọi thao tác quản trị ghi `audit_logs`.

## 2. Firestore Rules và Indexes
```
firebase deploy --only firestore:rules,firestore:indexes
```
Hoặc dán `firestore.rules` vào Console → Firestore → Rules → Publish.

### Giải thích Rules
- Vai trò lấy từ `request.auth.token.role`; `isStaff()` còn kiểm tra hồ sơ `users/{uid}`.
- `users/{uid}`: khách đọc/sửa **chỉ** `fullName`, `phoneNumber`, `updatedAt`; không sửa được `role`, `isActive`.
- `users/{uid}/orders`: khách chỉ **đọc** đơn của mình; **không ai ghi** từ client.
- `collectionGroup('orders')` và `collectionGroup('variants')`: chỉ nhân viên đọc.
- `products`, `variants`: khách (kể cả chưa đăng nhập) chỉ đọc sản phẩm `isActive == true`; không ai ghi từ client.
- `coupons`: khách đã đăng nhập đọc mã đang hoạt động; không ai ghi từ client.
- `audit_logs`: chỉ Super Admin đọc; không ai ghi.
- `meta`: đóng hoàn toàn.
- Admin **không** đọc được giỏ hàng, địa chỉ, wishlist của khách (hạn chế dữ liệu nhạy cảm).
- Mọi đường dẫn khác: từ chối.

## 3. Kiểm thử Rules bằng Emulator
```
npm install -g firebase-tools
cd rules-tests
npm install
npm test
```
Cần Java. Bộ test gồm 19 ca (customer không sửa role, không đọc đơn người khác, không ghi đơn, quyền thu hồi bị chặn ngay, audit_logs chỉ Super Admin...).

## 4. Thu hồi quyền hiệu lực ra sao
Khi Super Admin thu hồi: (1) claim bị xóa, (2) `users/{uid}.role` đặt lại `customer`, (3) refresh token bị thu hồi. Vì Rules và Functions đối chiếu thêm hồ sơ `users/{uid}`, tài khoản mất quyền **ngay lập tức** dù token cũ chưa hết hạn (tối đa ~1 giờ).
