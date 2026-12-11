# Phân tích source và danh sách file thay đổi

## 1. Hiện trạng đã phân tích (trước khi sửa)
| Thành phần | Thực tế trong source |
|---|---|
| Công nghệ | Flutter (package `nikestore`), Firebase Auth + Cloud Firestore. Firebase đã cấu hình cho Android, Web, Windows |
| Sản phẩm | 13 sản phẩm **hard-code** trong `lib/data/product_data.dart`; `Product.id` kiểu `int`; mỗi sản phẩm 3 màu, mỗi màu có danh sách size, ảnh asset |
| Danh mục / mã giảm giá | Hard-code (`productCategories`, `coupon_data.dart`) |
| Hồ sơ | `users/{uid}` tạo lúc mở màn Hồ sơ (`getOrCreateProfile`) → **tài khoản chưa từng mở Hồ sơ không có document** |
| Dữ liệu người dùng | `users/{uid}/addresses`, `/wishlist` (id = productId), `/cart` (id = productId_màu_size), `/orders` |
| Đơn hàng | **Client tự ghi đơn, tự hủy, tự đổi trạng thái** (có nút DEMO). Không có kho. Không có vai trò |
| Rules cũ | Chỉ chủ tài khoản; không có admin |

Kết luận: khách hàng đang có thể tự đổi trạng thái đơn và không có tồn kho → bắt buộc chuyển logic nhạy cảm lên backend.

## 2. Thiết kế đã chọn
- **Vai trò**: Custom Claims `role` (`admin`/`super_admin`; không có claim = customer) + `active`. Hồ sơ `users/{uid}.role` là bản phản chiếu do Functions ghi, dùng để thu hồi quyền ngay.
- **Ghi dữ liệu nhạy cảm chỉ qua Cloud Functions (Admin SDK)**: đơn hàng, kho, sản phẩm, danh mục, mã giảm giá, nhân sự, audit log. Rules cấm client ghi các nơi này.
- **Giữ nguyên schema đang chạy** để không vỡ app/ dữ liệu cũ: `Product.id` int (doc id = `"1".."13"`), `productCode`, `categories[]`, `colors[]` nhúng trong sản phẩm. Tồn kho ở `products/{id}/variants/{màu_size}`.
- **Đơn hàng giữ ở `users/{uid}/orders`**; Admin dùng `collectionGroup('orders')` (cần index). Không di chuyển đơn cũ.
- **Customer App** vẫn dùng cùng Model/Service; chỉ đổi nguồn dữ liệu và đường đi của đặt/hủy đơn.

## 3. Điểm khác so với đề xuất ban đầu (có chủ đích)
1. `initializeSuperAdmin` là **script** (`scripts/create-super-admin.js`), không phải Cloud Function gọi từ ngoài (an toàn hơn).
2. `restoreInventory` không là hàm riêng: hoàn kho nằm trong `cancelOrder` / `updateOrderStatus(cancelled)` cùng transaction để đảm bảo đúng một lần.
3. Sản phẩm dùng tên trường hiện có (`productCode`, `categories`, `colors[].sideImage/topImage`) thay vì `code`, `category`, `images`.
4. Ảnh sản phẩm: URL hoặc đường dẫn asset; **chưa** có upload lên Firebase Storage.
5. Thêm `upsertCategory`, `deleteCategory`, `lookupUserByEmail`, `setStaffActive`, `upsertProduct`, `upsertCoupon` (cần cho các trang quản trị yêu cầu).
6. Doc id mã giảm giá = mã viết hoa (tra cứu trực tiếp, đúng trong transaction).
7. Thanh toán online vẫn là **mô phỏng** (như trước), chưa nối cổng thật.
8. Thống kê tính phía client trên tối đa 1000 đơn mới nhất.

## 4. File THÊM MỚI
- `functions/` (TypeScript): `src/{index,admin,auth,audit,validate,logic,orders,catalog,staff}.ts`, `test/logic.test.ts`, `package.json`, `tsconfig.json`
- `firestore.rules`, `firestore.indexes.json`, `.firebaserc`
- `scripts/`: `seed-firestore.js`, `create-super-admin.js`, `migrate-legacy.js`, `_init.js`, `data/{products,categories,coupons}.json`
- `rules-tests/` (bộ test Rules cho Emulator)
- `admin/` (Admin Web Flutter, 26 file Dart + `web/`)
- Customer App: `lib/services/{product,category,coupon}_service.dart`, `lib/widgets/app_image.dart`
- `docs/`, `FIREBASE_UPDATES.txt`

## 5. File CHỈNH SỬA (chỉ phần cần thiết)
| File | Thay đổi |
|---|---|
| `pubspec.yaml` | thêm `cloud_functions` |
| `firebase.json` | **giữ** cấu hình FlutterFire, thêm `firestore`, `functions`, `hosting`, `emulators` |
| `lib/Models/product.dart`, `product_color.dart` | thêm `brand`, `isActive`, `fromFirestore`/`fromMap` (giá trị mặc định → `product_data.dart` vẫn hợp lệ) |
| `lib/Models/coupon.dart` | thêm giới hạn lượt, thời hạn, `isActive`, `fromFirestore` |
| `lib/screens/home_screen.dart`, `wishlist_screen.dart` | đọc sản phẩm / danh mục từ Firestore (loading, lỗi, thử lại) |
| `lib/screens/product_detail_screen.dart` | hiển thị tồn kho theo size, khóa size hết hàng |
| `lib/screens/cart_screen.dart` | tra cứu mã giảm giá trên Firestore |
| `lib/screens/checkout_screen.dart` | gửi `requestId`, hiện lỗi từ máy chủ (hết hàng, mã hết hạn) |
| `lib/screens/order_detail_screen.dart` | bỏ nút DEMO đổi trạng thái |
| `lib/services/order_service.dart` | đặt / hủy đơn qua Cloud Functions |
| `lib/services/auth_service.dart` | đảm bảo có hồ sơ `users/{uid}` khi đăng ký / đăng nhập |
| `cart_screen`, `checkout_screen`, `wishlist_screen`, `product_detail_screen`, `order_history_screen`, `order_detail_screen`, `widgets/home/product_card.dart` | `Image.asset` → `AppImage` (hỗ trợ URL) |

**Không xóa file nào.** `product_data.dart` và `coupon_data.dart` còn nguyên (dùng làm nguồn seed / danh mục dự phòng).

## 6. Rủi ro migration và cách xử lý
| Rủi ro | Xử lý |
|---|---|
| Deploy Rules mới trước khi cài app mới → app cũ đặt hàng lỗi | Cài bản app mới trước/cùng lúc; ghi rõ ở `FIREBASE_UPDATES.txt` |
| Tài khoản cũ chưa có `users/{uid}` | `migrate-legacy.js` tạo; app mới tự tạo khi đăng nhập |
| Đơn cũ chưa từng trừ kho | không có `stockDeducted` → hủy sẽ **không** hoàn kho (tránh tăng kho ảo) |
| Seed chạy lại ghi đè tồn kho | seed chỉ tạo biến thể chưa có; `--update` vẫn giữ tồn kho |
| Trùng id sản phẩm khi Admin thêm mới | bộ đếm `meta/counters` trong transaction; seed đặt bằng 13 |
| Token Admin cũ còn hiệu lực sau thu hồi | Rules + Functions đối chiếu hồ sơ `users/{uid}`; refresh token bị thu hồi |
| Index collectionGroup chưa xong | `firestore.indexes.json`; chờ vài phút sau deploy |
| Cần gói Blaze | ghi rõ ở hướng dẫn |
| Xung đột phiên bản `cloud_functions` | để `any`; xem hướng dẫn xử lý |
| Ảnh asset không hiện trong Admin Web | hiển thị biểu tượng thay thế; có hướng dẫn bật |
