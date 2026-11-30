#!/bin/bash
set -e

cd "$(dirname "$0")"
BUILD_TYPE=${1:-release}

# Auto-increment: X.Y.Z+N -> X.Y.(Z+1)+(N+1)
if [[ -f pubspec.yaml ]]; then
  LINE=$(grep 'version:' pubspec.yaml | head -1)
  if [[ $LINE =~ version:[[:space:]]*([0-9]+)\.([0-9]+)\.([0-9]+)\+([0-9]+) ]]; then
    PATCH=${BASH_REMATCH[3]}
    VCODE=${BASH_REMATCH[4]}
    PATCH=$((PATCH + 1))
    VCODE=$((VCODE + 1))
    sed -i "s/version: .*/version: ${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$PATCH+$VCODE/" pubspec.yaml
    echo "Version: ${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$PATCH+$VCODE"
  fi
fi

echo "Building $BUILD_TYPE APK..."
docker run --rm   -v "$(pwd):/app"   -v /home/fagot/.gradle-cache:/root/.gradle   -v /home/fagot/.pub-cache:/root/.pub-cache   ghcr.io/cirruslabs/flutter:3.27.0   sh -c "cd /app && flutter build apk --$BUILD_TYPE"
echo "APK ready"
