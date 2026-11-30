#!/usr/bin/env bash
set -e

echo "============================================================"
echo "BUILDING BANANA LEAF DISEASE DETECTOR RELEASE APK"
echo "============================================================"

# Check if local flutter has Android toolchain configured
if flutter doctor | grep -q "\[√\] Android toolchain"; then
    echo "Local Android SDK detected. Building with host Flutter..."
    flutter build apk --release
else
    echo "Building using reproducible Docker Android builder container..."
    docker compose run --rm android-builder bash -c "git config --global --add safe.directory /workspace && flutter build apk --release"
fi

echo "============================================================"
echo "BUILD COMPLETED SUCCESSFULLY!"
echo "APK Location: build/app/outputs/flutter-apk/app-release.apk"
echo "============================================================"
