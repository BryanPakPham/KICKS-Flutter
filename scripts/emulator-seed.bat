@echo off
REM Nạp dữ liệu mẫu vào Emulator (emulator PHAI dang chay):
REM   - 13 sản phẩm, 39 biến thể (tồn kho 20), danh mục, mã giảm giá
REM   - Tài khoản Super Admin:  admin@kicks.local  /  Admin@123
if "%KICKS_PROJECT%"=="" set KICKS_PROJECT=kicks-flutter-dev
set GCLOUD_PROJECT=%KICKS_PROJECT%
set FIRESTORE_EMULATOR_HOST=127.0.0.1:8080
set FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099

cd /d "%~dp0"
if not exist node_modules call npm install

call node seed-firestore.js
if errorlevel 1 goto :err
call node create-super-admin.js --email admin@kicks.local --password Admin@123 --name "Super Admin" --force
if errorlevel 1 goto :err

echo.
echo === XONG. Dang nhap Admin Web bang admin@kicks.local / Admin@123 ===
pause
goto :eof

:err
echo.
echo [LOI] Seed that bai. Emulator da chay chua?
pause
