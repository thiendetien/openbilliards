@echo off
rem Bida Sim - choi thu bang nick thu: da dang nhap, mo khoa tat ca. Khong dung toi nick that.
rem Mo them lan nua khi dang chay thi duoc nick thu 2, hai nick danh Online voi nhau duoc.
rem Can: Godot 4.8 o C:\Users\Admin\tools\godot (hoac sua GODOT ben duoi) va Node.js.
setlocal
set "GODOT=%USERPROFILE%\tools\godot\Godot_v4.8-stable_win64.exe"
set "HERE=%~dp0"

if not exist "%GODOT%" (
  echo Khong tim thay Godot tai: %GODOT%
  pause
  exit /b 1
)
where node >nul 2>nul || (
  echo Chua co Node.js: https://nodejs.org
  pause
  exit /b 1
)
if not exist "%HERE%game\bin\pool_godot.dll" (
  echo Chua co thu vien vat ly: mo ChoiGame.bat mot lan truoc da.
  pause
  exit /b 1
)

echo Dung dong cua so nay khi dang choi. Tat game thi no tu dong.
node "%HERE%game\tools\trial.mjs" %* || pause
