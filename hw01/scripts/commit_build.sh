#!/usr/bin/env bash
# Коммитит и пушит изменённый файл .build_number.
#
# Использование:
#   ./commit_build.sh [путь-к-файлу]
#
# Отдельный скрипт нужен, чтобы:
#   1. В CI вызывать коммит только после успешной сборки и тестов.
#   2. Локально (make release) коммитить сразу после инкремента.

set -euo pipefail

BUILD_FILE="${1:-.build_number}"

# [skip ci] в сообщении коммита — специальный тег GitHub Actions.
# Он говорит: «не запускай workflow на этот коммит».
# Без него git push от бота запустил бы workflow заново → бесконечный цикл.
COMMIT_MESSAGE="Bump build number [skip ci]"

# Проверяем, что мы внутри git-репозитория. Если нет — просто выходим.
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Не git-репозиторий — коммит и push пропущены."
  exit 0
fi

# Раннер GitHub Actions не знает, от чьего имени коммитить.
# Если user.email не задан — настраиваем identity бота.
# Локально эта ветка не сработает: у вас identity уже настроен.
if ! git config user.email >/dev/null 2>&1; then
  git config user.email "github-actions[bot]@users.noreply.github.com"
  git config user.name "github-actions[bot]"
fi

# Добавляем файл в индекс, коммитим и пушим.
# git push origin HEAD — пушит текущую ветку в одноимённую ветку origin.
# Это надёжнее, чем просто `git push`, потому что не зависит от upstream-настроек.
git add "$BUILD_FILE"
git commit -m "$COMMIT_MESSAGE"
git push origin HEAD
echo "Изменение закоммичено и отправлено: $COMMIT_MESSAGE"
