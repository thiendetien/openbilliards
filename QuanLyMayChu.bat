@echo off
rem Bida Sim - nhap dup file nay de mo bang quan ly may chu (relay/dashboard.mjs).
title Bida Sim - quan ly may chu
where node >nul 2>nul || (
  echo Chua co Node.js: https://nodejs.org
  pause
  exit /b 1
)
node "%~dp0relay\dashboard.mjs" || pause
