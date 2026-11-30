#!/bin/bash
set -e
cd /home/fagot/sugar-food-app

echo "=== Повышение версии ==="
./bump_version.sh

echo ""
echo "=== Сборка APK ==="
docker run --rm \
  -v /home/fagot/sugar-food-app:/app \
  -v /home/fagot/.pub-cache:/root/.pub-cache \
  -v /home/fagot/.gradle-cache:/root/.gradle \
  -v android-sdk-cache:/opt/android-sdk-linux \
  ghcr.io/cirruslabs/flutter:3.27.0 sh -c 'cd /app && flutter build apk --release'

echo ""
echo "=== Готово ==="
ls -lh build/app/outputs/flutter-apk/app-release.apk
