@echo off
REM Build Android App Bundle (AAB) untuk diunggah ke Google Play.
REM Prasyarat:
REM   1. android\key.properties + upload-keystore.jks (sudah ada)
REM   2. android\local.properties berisi admob.appId=ca-app-pub-3845435069956123~XXXXXXXXXX
REM   3. admob.json (salin dari admob.example.json) berisi ID unit Banner & Native
setlocal
cd /d "%~dp0"
if not exist admob.json (
  echo [!] admob.json tidak ada - dipakai ID native bawaan di kode.
  echo     Salin admob.example.json menjadi admob.json lalu isi ID unit iklan dari AdMob.
  choice /M "Tetap build dengan ID uji"
  if errorlevel 2 exit /b 1
  call flutter build appbundle --release
) else (
  call flutter build appbundle --release --dart-define-from-file=admob.json
)
if errorlevel 1 exit /b 1
echo.
echo Selesai: build\app\outputs\bundle\release\app-release.aab
endlocal
