# Kiểm thử - trạng thái thực tế

**Trung thực về phạm vi:** môi trường mình làm việc **không có Flutter SDK, không truy cập được pub.dev, không tải được Firebase Emulator, và không có quyền vào Firebase project của bạn**. Vì vậy mình **chưa chạy** được `flutter analyze`, `flutter build`, Emulator hay triển khai thật. Bảng dưới ghi rõ cái gì đã kiểm tra và cái gì bạn cần xác nhận.

## A. Đã kiểm tra
| Hạng mục | Kết quả |
|---|---|
| Cloud Functions - biên dịch TypeScript (`tsc`, strict) | ✔ không lỗi |
| Logic nghiệp vụ (giá, mã giảm giá, luồng trạng thái, điều kiện hủy, khóa biến thể) - `npm test` | ✔ 10/10 đạt |
| Cú pháp toàn bộ file Dart của Customer App và Admin Web (`dart format`) | ✔ không lỗi cú pháp |
| Cú pháp script Node (`node --check`) và bộ test Rules | ✔ |
| Đối chiếu: 13 sản phẩm / 39 màu xuất ra JSON, mọi ảnh asset tồn tại | ✔ |

## B. CHƯA chạy (bạn cần chạy)
| Hạng mục | Lệnh |
|---|---|
| `flutter pub get` + `flutter analyze` Customer App | thư mục gốc |
| `flutter pub get` + `flutter analyze` Admin Web | `cd admin` |
| Build Android / Web | `flutter build apk`, `cd admin && flutter build web` |
| Bộ test Rules (19 ca) bằng Emulator | `cd rules-tests && npm install && npm test` |
| Seed / migrate / tạo Super Admin trên Firebase thật | xem `docs/HUONG_DAN_01` |
| Transaction tồn kho và Cloud Functions với Firestore thật | cần deploy |

> Vì chưa biên dịch bằng Flutter, **có thể còn lỗi biên dịch nhỏ** (tên API, kiểu dữ liệu). Nếu `flutter analyze` báo lỗi, gửi lại nội dung lỗi để mình sửa.

## C. 15 kịch bản bắt buộc - cách xác nhận
| # | Kịch bản | Cơ chế bảo vệ | Cách tự kiểm tra | Tự động |
|---|---|---|---|---|
| 1 | Customer đăng nhập app bình thường | giữ nguyên luồng cũ | đăng nhập app | - |
| 2 | Customer đăng nhập Admin Web bị từ chối | `AuthGate` kiểm tra claims | đăng nhập Admin Web bằng tài khoản khách → thấy "Không có quyền truy cập" | - |
| 3 | Customer không tự sửa Role | Rules `users` chỉ cho `fullName/phoneNumber/updatedAt` | rules test #2, #3 | rules-tests |
| 4 | Admin đăng nhập Web thành công | Super Admin cấp quyền | cấp quyền → đăng nhập lại | - |
| 5 | Admin thêm sản phẩm | `upsertProduct` | Admin Web → Sản phẩm → Thêm | - |
| 6 | Sản phẩm mới hiện ở app Customer | Home đọc Firestore realtime | mở app, sản phẩm xuất hiện | - |
| 7 | Admin quản lý tồn kho | `updateInventory` | Admin Web → Tồn kho | - |
| 8 | Customer không đặt vượt tồn | transaction trong `createOrder` | đặt số lượng > tồn → báo "chỉ còn N" | logic có trong code; cần Emulator để test tự động |
| 9 | Admin cập nhật trạng thái đơn | `updateOrderStatus` | Admin Web → Đơn hàng → Xác nhận / Giao | luồng hợp lệ: unit test |
| 10 | Customer không tự chuyển đơn sang Delivered | Rules cấm ghi `orders`; app không còn nút demo | rules test: "KHÔNG ghi / đổi trạng thái đơn" | rules-tests |
| 11 | Super Admin cấp quyền Admin | `grantAdmin` | trang Nhân sự | - |
| 12 | Super Admin thu hồi quyền Admin | `revokeAdmin` | trang Nhân sự; Admin cũ bị chặn ngay | rules test "quyền bị thu hồi" |
| 13 | Admin không cấp được quyền cho người khác | `requireSuperAdmin` + trang Nhân sự ẩn | Admin không thấy mục Nhân sự; gọi hàm trực tiếp bị `permission-denied` | - |
| 14 | Customer không đọc đơn tài khoản khác | Rules `orders` theo chủ sở hữu | rules test #5 | rules-tests |
| 15 | Hủy đơn / hoàn kho không lặp | cờ `stockRestored` + trạng thái `cancelled` idempotent | hủy đơn 2 lần, xem tồn kho chỉ tăng 1 lần | cần Emulator |
