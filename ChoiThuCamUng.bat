@echo off
rem Bida Sim - choi thu ban cam ung tren PC: chuot thay ngon tay.
rem Can: Godot 4.8 o C:\Users\Admin\tools\godot (hoac sua GODOT ben duoi).
setlocal
set "GODOT=%USERPROFILE%\tools\godot\Godot_v4.8-stable_win64.exe"
set "HERE=%~dp0"

if not exist "%GODOT%" (
  echo Khong tim thay Godot tai: %GODOT%
  echo Tai Godot 4.8 tai https://godotengine.org/download roi giai nen vao thu muc tren.
  pause
  exit /b 1
)

if not exist "%HERE%game\bin\pool_godot.dll" (
  echo Chua co thu vien vat ly - dang build lan dau, vui long cho...
  pushd "%HERE%"
  "%USERPROFILE%\.cargo\bin\cargo.exe" build --release --manifest-path crates\pool-godot\Cargo.toml || (pause & exit /b 1)
  if not exist game\bin mkdir game\bin
  copy /y crates\pool-godot\target\release\pool_godot.dll game\bin\ >nul
  popd
)

echo.
echo   1. iPad
echo   2. iPhone
echo.
choice /c 12 /n /m "Chon may (1 hoac 2): "
set "DEVICE=ipad"
if errorlevel 2 set "DEVICE=iphone"

start "" "%GODOT%" --path "%HERE%game" -- --device=%DEVICE%
