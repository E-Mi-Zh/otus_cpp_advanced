#!/usr/bin/env bash
# Собирает полную версию вида MAJOR.MINOR.BUILD и печатает её в stdout.
#
# Использование:
#   ./get_version.sh [VERSION] [.build_number]
#
# VERSION       — файл с MAJOR.MINOR (по умолчанию VERSION в текущей директории).
# .build_number — файл с номером сборки (по умолчанию .build_number в текущей директории).

set -euo pipefail

VERSION_FILE="${1:-VERSION}"
BUILD_NUMBER_FILE="${2:-.build_number}"

if [[ ! -f "$VERSION_FILE" ]]; then
  echo "VERSION file not found: $VERSION_FILE" >&2
  exit 1
fi

MAJOR="$(cut -d. -f1 "$VERSION_FILE")"
MINOR="$(cut -d. -f2 "$VERSION_FILE")"

if [[ ! -f "$BUILD_NUMBER_FILE" ]]; then
  BUILD=0
else
  BUILD="$(cat "$BUILD_NUMBER_FILE")"
fi

echo "${MAJOR}.${MINOR}.${BUILD}"
