#!/usr/bin/env bash
# Увеличивает номер сборки в файле .build_number.
#
# Использование:
#   ./increment_build.sh [--no-commit] [путь-к-файлу]
#
# --no-commit  — только увеличить число, не делать git commit/push.
#                Нужно в CI: сначала собираем и тестируем, коммитим только при успехе.
# путь         — путь к файлу-счётчику. По умолчанию .build_number в текущей директории.

# set -euo pipefail — «строгий режим» bash:
#   -e  — остановиться при первой ошибке
#   -u  — ошибка при обращении к необъявленной переменной
#   -o pipefail — ошибка в пайпе, если упала любая из команд
set -euo pipefail

# Разбираем аргументы: если первый --no-commit, запоминаем и сдвигаем.
COMMIT=1
if [[ "${1:-}" == "--no-commit" ]]; then
  COMMIT=0
  shift
fi

# Теперь $1 — это путь к файлу-счётчику (если он был передан).
# ${1:-.build_number} — «взять $1, а если он не задан или пуст — .build_number».
BUILD_FILE="${1:-.build_number}"

# Блокировка: гарантирует, что только один процесс одновременно
# читает и увеличивает .build_number.
LOCK_FILE="${BUILD_FILE}.lock"
exec 9>"$LOCK_FILE"
flock 9

# Директория, где лежит сам скрипт. Нужна, чтобы найти commit_build.sh
# независимо от того, из какой директории запущен скрипт.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Если файла-счётчика ещё нет — создаём с нулём.
if [[ ! -f "$BUILD_FILE" ]]; then
  echo "Файл $BUILD_FILE не найден. Создаю с начальным значением 0."
  echo "0" > "$BUILD_FILE"
fi

# Читаем текущее значение и увеличиваем на 1.
# $(<"$BUILD_FILE") — быстрый способ прочитать файл в bash (без вызова cat).
CURRENT=$(<"$BUILD_FILE")
NEW=$((CURRENT + 1))
echo "$NEW" > "$BUILD_FILE"
echo "Номер сборки увеличен: $CURRENT -> $NEW"

# Если не --no-commit — коммитим и пушим через отдельный скрипт.
if [[ "$COMMIT" -eq 1 ]]; then
  "$SCRIPT_DIR/commit_build.sh" "$BUILD_FILE"
fi