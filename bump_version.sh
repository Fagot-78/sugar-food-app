#!/bin/bash
# Автоматическое повышение версии в pubspec.yaml

PUBSPEC="/home/fagot/sugar-food-app/pubspec.yaml"
CURRENT_VERSION=$(grep "^version:" "$PUBSPEC" | awk '{print $2}')

# Разбираем версию
MAJOR=$(echo $CURRENT_VERSION | cut -d. -f1)
MINOR=$(echo $CURRENT_VERSION | cut -d. -f2)
PATCH=$(echo $CURRENT_VERSION | cut -d. -f3 | cut -d+ -f1)
BUILD=$(echo $CURRENT_VERSION | grep -o '+[0-9]*' | tr -d '+')

# Повышаем патч
NEW_PATCH=$((PATCH + 1))

# Если нет build number, начинаем с 1
if [ -z "$BUILD" ]; then
  BUILD=1
else
  BUILD=$((BUILD + 1))
fi

NEW_VERSION="$MAJOR.$MINOR.$NEW_PATCH+$BUILD"

# Заменяем версию в pubspec.yaml
sed -i "s/^version: .*/version: $NEW_VERSION/" "$PUBSPEC"

echo "Версия обновлена: $CURRENT_VERSION → $NEW_VERSION"
