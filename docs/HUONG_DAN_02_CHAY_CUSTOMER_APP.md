# Hướng dẫn 02 - Chạy Customer App (Flutter)

Customer App nằm ở thư mục gốc của source.

## Chạy
```
flutter pub get
flutter run                 # chọn thiết bị Android / Chrome / Windows
```
Android Studio: mở thư mục gốc → chọn máy ảo → nút ▶ Run (`lib/main.dart`).
VS Code: mở thư mục gốc → `F5`.

Build:
```
flutter build apk           # Android
flutter build web           # Web (tùy chọn)
```
Nền tảng đã cấu hình Firebase: **Android, Web, Windows** (iOS/macOS/Linux chưa có cấu hình).

## Điều kiện để app hoạt động đầy đủ
1. Đã deploy Rules + Functions và chạy seed (xem `HUONG_DAN_01`). Chưa seed thì trang chủ trống.
2. Chức năng đặt hàng / hủy đơn gọi Cloud Functions → cần đã deploy.

## Những gì đã đổi so với bản cũ
- Sản phẩm, danh mục, mã giảm giá đọc từ Firestore (do Admin Web quản lý).
- Chi tiết sản phẩm hiển thị tồn kho theo size; size hết hàng bị khóa.
- Đặt hàng / hủy đơn do Cloud Functions xử lý (kiểm tra tồn kho, tính giá, hoàn kho).
- Nút `[DEMO]` đổi trạng thái đơn **đã bị xóa** (trạng thái nay do Admin cập nhật trên Admin Web).
- Thêm gói `cloud_functions` trong `pubspec.yaml` (để `any`, pub tự chọn bản tương thích; có thể ghim phiên bản sau khi `pub get`).
- Mọi chức năng khác (đăng nhập, đăng ký, tìm kiếm, wishlist, giỏ hàng, địa chỉ, hồ sơ, lịch sử đơn...) giữ nguyên.

## Lỗi thường gặp
- **Trang chủ trống / "Không thể tải sản phẩm"**: chưa seed hoặc chưa deploy Rules mới.
- **"Chức năng chưa được triển khai trên máy chủ"** khi đặt hàng: chưa deploy Functions (hoặc khác vùng).
- **`flutter pub get` báo xung đột phiên bản cloud_functions**: chạy `flutter pub add cloud_functions` để pub chọn bản tương thích với `firebase_core`.
