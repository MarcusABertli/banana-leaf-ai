#!/usr/bin/env bash
# One-command Release APK build using Docker
set -e
echo "==================================================="
echo "Building Banana Leaf AI Release APK via Docker..."
echo "==================================================="
docker compose run --rm android-builder
echo ""
echo "Done! Check the generated release APK at:"
echo "build/app/outputs/flutter-apk/app-release.apk"
echo "==================================================="
