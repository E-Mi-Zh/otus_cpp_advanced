#!/usr/bin/env bash
set -euo pipefail

# Путь к файлу-счётчику относительно корня репозитория или папки
BUILD_FILE="${1:-.build_number}"
COMMIT_MESSAGE="Bump build number [skip ci]"

if [[ ! -f "$BUILD_FILE" ]]; then
  echo "Файл $BUILD_FILE не найден. Создаю с начальным значением 0."
  echo "0" > "$BUILD_FILE"
fi

CURRENT=$(<"$BUILD_FILE")
NEW=$((CURRENT + 1))
echo "$NEW" > "$BUILD_FILE"

echo "Номер сборки увеличен: $CURRENT -> $NEW"

# Коммитим изменение, если мы внутри git-репозитория
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git add "$BUILD_FILE"
  git commit -m "$COMMIT_MESSAGE"
  echo "Изменение закоммичено с сообщением: $COMMIT_MESSAGE"

  # Пушим изменение в удалённый репозиторий
  git push origin HEAD
  echo "Изменение отправлено в origin"
else
  echo "Не git-репозиторий — коммит и push пропущены."
fi
