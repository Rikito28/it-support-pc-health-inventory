@echo off
setlocal EnableExtensions
title 1-Click PC Health ^& Asset Inventory - Launcher

:: ============================================================================
:: 1. Validasi dan Eskalasi Hak Akses Administrator
:: ============================================================================
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo ============================================================================
    echo [INFO] Hak akses Administrator diperlukan untuk menjalankan skrip ini.
    echo [INFO] Meminta izin UAC Administrator secara otomatis...
    echo ============================================================================
    set "BATCH_PATH=%~f0"
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath 'cmd.exe' -ArgumentList ('/c call ' + [char]34 + $env:BATCH_PATH + [char]34) -Verb RunAs"
    if errorlevel 1 (
        echo.
        echo [PERINGATAN] Permintaan hak akses Administrator dibatalkan atau gagal.
        pause
    )
    exit /b
)

:: ============================================================================
:: 2. Penyesuaian Direktori Kerja ke Folder Proyek
:: ============================================================================
cd /d "%~dp0"

echo ============================================================================
echo   1-Click PC Health ^& Asset Inventory
echo ============================================================================
echo Direktori kerja : "%CD%"
echo.

:: ============================================================================
:: 3. Validasi Keberadaan Skrip Utama PowerShell
:: ============================================================================
set "TARGET_SCRIPT=scripts\Invoke-PCHealthInventory.ps1"
if not exist "%TARGET_SCRIPT%" (
    echo [GALAT] Berkas skrip utama tidak ditemukan: "%CD%\%TARGET_SCRIPT%"
    echo Pastikan struktur folder proyek lengkap dan jalankan ulang peluncur ini.
    echo.
    pause
    exit /b 1
)

:: ============================================================================
:: 4. Eksekusi Skrip Utama PowerShell
:: ============================================================================
echo [INFO] Menjalankan %TARGET_SCRIPT% ...
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%TARGET_SCRIPT%"
set "PS_EXIT=%errorlevel%"

:: ============================================================================
:: 5. Penutup Terminal
:: ============================================================================
echo.
echo ============================================================================
if "%PS_EXIT%"=="0" (
    echo [SELESAI] Seluruh proses pemeliharaan dan inventarisasi telah selesai.
) else (
    echo [SELESAI DENGAN PERINGATAN] Skrip berakhir dengan kode keluar: %PS_EXIT%
)
echo Silakan periksa ringkasan di atas, folder reports\, dan folder logs\.
echo ============================================================================
pause
exit /b %PS_EXIT%
