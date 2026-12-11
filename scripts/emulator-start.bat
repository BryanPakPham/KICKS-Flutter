@echo off
REM Khởi động Firebase Emulator (Auth + Firestore + Functions + giao diện web).
REM Dữ liệu được lưu vào thư mục emulator-data khi tắt (Ctrl+C) và nạp lại lần sau.
REM Nếu app dùng project Firebase khác, đặt trước:  set KICKS_PROJECT=<projectId trong lib/firebase_options.dart>
if "%KICKS_PROJECT%"=="" set KICKS_PROJECT=kicks-flutter-dev

cd /d "%~dp0..\functions"
call npm install
if errorlevel 1 goto :err
call npm run build
if errorlevel 1 goto :err

cd /d "%~dp0.."
set IMPORT=
if exist emulator-data\firebase-export-metadata.json set IMPORT=--import=emulator-data

echo.
echo === Emulator UI: http://localhost:4000  (Ctrl+C de tat va luu du lieu) ===
call firebase emulators:start --project %KICKS_PROJECT% %IMPORT% --export-on-exit=emulator-data
goto :eof

:err
echo.
echo [LOI] Khong build duoc Cloud Functions. Xem thong bao phia tren.
pause
