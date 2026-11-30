@echo off
echo ============================================================
echo BUILDING BANANA LEAF DISEASE DETECTOR RELEASE APK
echo ============================================================

REM Check if host Flutter has a valid Android toolchain
flutter doctor 2>nul | findstr /C:"[√] Android toolchain" >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    echo Local Android SDK detected.
    echo Building release APK using host Flutter...
    call flutter pub get
    call flutter build apk --release
) else (
    echo Host Android SDK not configured.
    echo Building release APK using reproducible Docker container...
    docker compose run --rm android-builder
)

if exist build\app\outputs\flutter-apk\app-release.apk (
    echo ============================================================
    echo BUILD COMPLETED SUCCESSFULLY!
    echo APK Location: build\app\outputs\flutter-apk\app-release.apk
    echo ============================================================
) else (
    echo ============================================================
    echo [ERROR] Build failed or APK not found at expected location.
    echo ============================================================
    exit /b 1
)
