# Hướng dẫn 03 - Chạy Admin Web

Admin Web là một ứng dụng Flutter Web riêng trong thư mục `admin/`, dùng **chung** Firebase Authentication và Firestore với Customer App.

## Chạy (Chrome)
```
cd admin
flutter pub get
flutter run -d chrome
```
Android Studio: File → Open → chọn thư mục `admin` → thiết bị **Chrome (web)** → ▶.
VS Code: mở thư mục `admin` → chọn thiết bị Chrome → `F5`.

Build để triển khai:
```
cd admin
flutter build web
firebase deploy --only hosting     # chạy ở thư mục gốc, public = admin/build/web
```

## Đăng nhập
- Dùng tài khoản đã được cấp quyền (Super Admin tạo bằng script, Admin do Super Admin cấp ở trang **Nhân sự**).
- Tài khoản **Customer** đăng nhập sẽ thấy màn hình "Không có quyền truy cập".
- Vừa được cấp / thu hồi quyền: **đăng xuất rồi đăng nhập lại**.

## Các trang
| Trang | Ai dùng | Nội dung |
|---|---|---|
| Tổng quan | Admin, Super Admin | Thẻ thống kê, biểu đồ doanh thu ngày/tháng, bán chạy, sắp hết hàng |
| Sản phẩm | Admin+ | Thêm/sửa/ẩn, màu, size, tồn kho ban đầu, xem trước |
| Danh mục | Admin+ | Thêm, đổi tên, xóa |
| Tồn kho | Admin+ | Tồn từng màu+size, cảnh báo sắp hết, +/-/đặt số lượng |
| Đơn hàng | Admin+ | Tìm, lọc ngày/trạng thái, chi tiết, xác nhận, giao hàng, hủy |
| Khách hàng | Admin+ | Danh sách, thông tin, lịch sử mua |
| Mã giảm giá | Admin+ | Tạo/sửa/khóa, loại, tối thiểu, giới hạn lượt, thời hạn |
| Báo cáo | Admin+ | Doanh thu theo khoảng ngày, đơn thành công/hủy, bán chạy, thống kê kho |
| Nhân sự | **Chỉ Super Admin** | Tìm email, cấp/thu hồi/khóa Admin |
| Nhật ký | **Chỉ Super Admin** | Lịch sử hành động quản trị |

## Ảnh sản phẩm
Mọi thao tác ghi (thêm/sửa sản phẩm, kho, mã giảm giá, đơn hàng) đi qua Cloud Functions.
- Ảnh sản phẩm lưu dạng **URL (https://...)** hoặc **đường dẫn asset** (`assets/images/products/...`).
- 13 sản phẩm cũ dùng đường dẫn asset của Customer App. Trong Admin Web các ảnh này hiện **biểu tượng thay thế** vì asset không nằm trong app Admin (không ảnh hưởng dữ liệu). Muốn xem ảnh thật trong Admin Web: copy thư mục `assets/images/products` vào `admin/assets/images/products` rồi khai báo từng thư mục con trong `admin/pubspec.yaml` mục `flutter: assets:`.
- Sản phẩm mới do Admin tạo nên dùng URL ảnh (ví dụ ảnh đã upload lên Firebase Storage hoặc CDN). Customer App hiển thị cả hai loại.
- Mình **chưa** làm upload ảnh trực tiếp lên Firebase Storage (cần bật Storage, thêm Rules và plugin chọn file).

## Giới hạn dữ liệu hiển thị
Admin Web tải tối đa 1000 đơn mới nhất và 2000 người dùng (đủ cho quy mô đồ án). Thống kê doanh thu chỉ tính trên các đơn đã tải.
