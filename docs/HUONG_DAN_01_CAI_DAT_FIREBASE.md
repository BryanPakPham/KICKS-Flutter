# Hướng dẫn 01 - Cài đặt và cấu hình Firebase

Làm theo đúng thứ tự. Danh sách đầy đủ mọi thay đổi phía Firebase nằm trong `FIREBASE_UPDATES.txt`.

## 1. Công cụ cần có
- **Node.js 22** (https://nodejs.org) - kiểm tra: `node -v`
- **Firebase CLI**: `npm install -g firebase-tools` rồi `firebase login`
- **Flutter SDK** (đã có từ trước)
- **Java** (chỉ cần nếu chạy Firebase Emulator để test Rules)

## 2. Gói Blaze và Authentication
1. Firebase Console → project **kicks-flutter-dev** (hoặc project của bạn) → Usage and billing → nâng lên **Blaze**. Cloud Functions bắt buộc có Blaze.
2. Build → Authentication → Sign-in method → bật **Email/Password**.
3. Build → Firestore Database phải tồn tại (đã có từ trước).

> Nếu dùng project Firebase khác `kicks-flutter-dev`: sửa `.firebaserc`, và chạy `flutterfire configure` để cập nhật `lib/firebase_options.dart` (cả `admin/lib/firebase_options.dart`).

## 3. Liên kết CLI với project
Mở terminal tại thư mục gốc của source (nơi có `firebase.json`):
```
firebase use kicks-flutter-dev
```

## 4. Triển khai Rules, Indexes, Functions
Chi tiết ở `HUONG_DAN_04_TRIEN_KHAI_FUNCTIONS_VA_RULES.md`. Tóm tắt:
```
firebase deploy --only firestore:rules,firestore:indexes
cd functions && npm install && npm run build && cd ..
firebase deploy --only functions
```

## 5. Chuẩn bị chạy script (seed / migrate / Super Admin)
1. Firebase Console → ⚙ Project settings → **Service accounts** → **Generate new private key** → lưu file JSON **ngoài** thư mục source.
2. Đặt biến môi trường (mỗi lần mở terminal mới):
   - Windows PowerShell: `$env:GOOGLE_APPLICATION_CREDENTIALS="D:\keys\kicks.json"`
   - macOS/Linux: `export GOOGLE_APPLICATION_CREDENTIALS=/duong/dan/kicks.json`
3. Cài thư viện cho script: `cd scripts && npm install`

> Không bao giờ commit file service account và không đưa vào app Flutter.

## 6. Migrate dữ liệu cũ (giữ nguyên, chỉ bổ sung)
```
cd scripts
node migrate-legacy.js --dry-run     # xem trước, chưa ghi gì
node migrate-legacy.js               # chạy thật
```
Việc làm: bổ sung `role="customer"` cho hồ sơ cũ, tạo hồ sơ cho tài khoản chưa có, thêm `userId` cho đơn hàng cũ. **Không xóa, không di chuyển** đơn / địa chỉ / wishlist / giỏ hàng.

## 7. Chuyển 13 sản phẩm + danh mục + mã giảm giá lên Firestore
```
node seed-firestore.js --dry-run     # xem trước
node seed-firestore.js               # chạy thật (tồn kho mặc định 20 mỗi biến thể)
node seed-firestore.js --stock 50    # đặt tồn kho ban đầu khác
```
- Chạy lại nhiều lần an toàn: sản phẩm/biến thể đã có sẽ bị bỏ qua, **không ghi đè tồn kho đã chỉnh**.
- `--update` để cập nhật lại thông tin sản phẩm đã có (vẫn giữ tồn kho).
- Dữ liệu nguồn: `scripts/data/products.json` (trích từ `lib/data/product_data.dart`: 13 sản phẩm, 39 màu, ảnh/tên/giá/size giữ nguyên), `categories.json`, `coupons.json`.
- `lib/data/product_data.dart` và `coupon_data.dart` **vẫn được giữ** (không xóa).

## 8. Tạo Super Admin đầu tiên
1. Đăng ký một tài khoản trong app Customer (hoặc để script tạo mới bằng `--password`).
2. ```
   cd scripts
   node create-super-admin.js --email ban@example.com
   ```
   Hoặc tạo mới: `node create-super-admin.js --email ban@example.com --password "MatKhau@123" --name "Ten Ban"`
3. Đăng nhập Admin Web (đăng xuất rồi đăng nhập lại nếu đã mở).

Script từ chối nếu đã có Super Admin (trừ khi thêm `--force`).

## 9. Chạy trên Emulator thay vì dữ liệu thật (tùy chọn)
```
firebase emulators:start --only auth,firestore,functions
```
Terminal khác: đặt `FIRESTORE_EMULATOR_HOST=127.0.0.1:8080` và `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099` rồi chạy các script như trên.
