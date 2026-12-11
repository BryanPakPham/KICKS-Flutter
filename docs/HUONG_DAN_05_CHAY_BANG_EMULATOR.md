# Hướng dẫn 05 - Chạy toàn bộ bằng Firebase Emulator (không cần Blaze, không cần thẻ, không cần quyền project)

Emulator chạy Authentication + Firestore + Cloud Functions **ngay trên máy bạn**. Mọi code (Rules, Functions, Admin Web, Customer App) giữ nguyên.

**Trên Firebase thật bạn KHÔNG phải làm gì**: không nâng Blaze, không deploy Rules/Functions, không tải service account, không cần đăng nhập `firebase login`.

Giới hạn: dữ liệu chỉ nằm trên máy bạn (lưu vào thư mục `emulator-data` khi tắt), người khác không truy cập từ xa được, và phải bật emulator mỗi lần dùng.

## 1. Cài một lần
1. **Node.js 22** (nodejs.org). Kiểm tra: `node -v`
2. **Java 17 trở lên** (tải Temurin/OpenJDK). Kiểm tra: `java -version`
3. Firebase CLI: `npm install -g firebase-tools`
4. Lần đầu chạy emulator, CLI tự tải các file `.jar` (cần Internet, vài chục MB).

## 2. Bật Emulator (Terminal 1 - để mở suốt)
Windows: nhấp đúp `scripts\emulator-start.bat`, hoặc trong terminal tại thư mục gốc:
```
scripts\emulator-start.bat
```
macOS/Linux: `./scripts/emulator-start.sh`

Script tự `npm install`, `npm run build` cho Functions rồi khởi động. Khi thấy bảng:
```
✔  All emulators ready!
│ Authentication │ 127.0.0.1:9099
│ Functions      │ 127.0.0.1:5001
│ Firestore      │ 127.0.0.1:8080
│ Emulator UI    │ http://127.0.0.1:4000
```
là xong. Mở http://localhost:4000 để xem dữ liệu, user, log Functions.

> Dùng project Firebase khác `kicks-flutter-dev` (sau `flutterfire configure`)? Trước khi chạy, đặt `set KICKS_PROJECT=<projectId trong lib/firebase_options.dart>` (PowerShell: `$env:KICKS_PROJECT="..."`).

## 3. Nạp dữ liệu mẫu (Terminal 2, chỉ lần đầu)
Với emulator đang chạy:
```
scripts\emulator-seed.bat
```
Việc làm: tạo 13 sản phẩm + 39 biến thể (tồn kho 20) + danh mục + mã giảm giá, và tài khoản **Super Admin**:
- Email: `admin@kicks.local`
- Mật khẩu: `Admin@123`

Tắt emulator bằng `Ctrl+C` ở Terminal 1 → dữ liệu được lưu vào `emulator-data`, lần sau tự nạp lại (không cần seed lại).

## 4. Chạy Customer App ở chế độ emulator
Thêm cờ `--dart-define=USE_EMULATOR=true`.

**VS Code** (đã tạo sẵn `.vscode/launch.json`)
1. File → Open Folder → thư mục gốc `KICKS-Flutter-main`.
2. Terminal: `flutter pub get`.
3. Mở Run and Debug (`Ctrl+Shift+D`) → chọn **KICKS - Emulator** → `F5`.
4. Chọn thiết bị (máy ảo Android, Chrome hoặc Windows).

Hoặc dùng terminal: `flutter run --dart-define=USE_EMULATOR=true`

**Android Studio**
1. File → Open → thư mục gốc, terminal `flutter pub get`.
2. Menu cấu hình cạnh nút ▶ → **Edit Configurations...** → chọn `main.dart`.
3. Ô **Additional run args** nhập: `--dart-define=USE_EMULATOR=true` → OK.
4. Chọn máy ảo → ▶ Run.

Xem cửa sổ Run, phải có dòng `>>> ĐANG DÙNG FIREBASE EMULATOR tại ...`. Không thấy dòng này nghĩa là app đang trỏ Firebase thật.

Địa chỉ tự chọn: máy ảo Android → `10.0.2.2`; Chrome và Windows → `127.0.0.1`. Máy Android **thật**: thêm `--dart-define=EMULATOR_HOST=<IP LAN của máy tính>` và cho emulator lắng nghe mọi địa chỉ (thêm `"host": "0.0.0.0"` vào từng emulator trong `firebase.json`).

## 5. Chạy Admin Web ở chế độ emulator (cửa sổ riêng)
**VS Code:** File → Open Folder → thư mục `admin` → `flutter pub get` → Run and Debug chọn **KICKS Admin - Emulator** → `F5`.
Hoặc: `cd admin && flutter run -d chrome --dart-define=USE_EMULATOR=true`

**Android Studio:** File → Open → `admin`, `flutter pub get`, Edit Configurations → Additional run args `--dart-define=USE_EMULATOR=true`, thiết bị **Chrome (web)** → ▶.

Đăng nhập `admin@kicks.local` / `Admin@123`. Muốn thêm Admin: đăng ký một tài khoản trong Customer App, rồi vào **Nhân sự** cấp quyền (người đó đăng xuất / đăng nhập lại).

## 6. Kiểm thử Security Rules (tùy chọn)
Với cùng Emulator đã cài:
```
cd rules-tests
npm install
npm test
```
19 ca kiểm thử Rules chạy trên emulator Firestore.

## 7. Lỗi thường gặp
| Hiện tượng | Cách xử lý |
|---|---|
| `java: command not found` | Cài Java 17+ và mở lại terminal |
| Emulator báo cổng 8080/9099/5001/4000 đang bận | Tắt chương trình đang chiếm cổng, hoặc đổi cổng trong `firebase.json` **và** `lib/config/emulator_config.dart`, `admin/lib/core/emulator_config.dart` |
| App không thấy sản phẩm | Chưa chạy `emulator-seed`, hoặc app chưa bật cờ `USE_EMULATOR` |
| Đặt hàng báo lỗi kết nối | Emulator Functions chưa chạy hoặc build lỗi (xem Terminal 1) |
| Android: lỗi "Cleartext HTTP traffic not permitted" | Chạy ở chế độ **debug** (đã cho phép HTTP trong manifest debug). Release không dùng emulator |
| Máy ảo Android không kết nối | Dùng đúng `10.0.2.2`, không dùng `localhost` |
| Sau khi tắt emulator mất dữ liệu | Tắt bằng **Ctrl+C** (không đóng cửa sổ đột ngột) để nó kịp lưu vào `emulator-data` |
| Emulator báo Node không khớp 22 | Dùng Node 22, hoặc bỏ qua cảnh báo nếu Functions vẫn chạy |

## 8. Chuyển sang Firebase thật sau này
Bỏ cờ `--dart-define=USE_EMULATOR=true` và làm theo `HUONG_DAN_01`. Không phải sửa code.
