#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# Настройки
# ============================================================

# Определяем пути относительно расположения скрипта,
# а не текущего рабочего каталога, из которого он был запущен.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"

APP_NAME="${APP_NAME:-$(basename -- "$PROJECT_DIR")}"
BUILD_DIR="${BUILD_DIR:-build}"

BUILD_FILE="$PROJECT_DIR/.build_number"
VERSION_FILE="$PROJECT_DIR/VERSION"

# Режим работы:
#   new     — увеличить номер сборки и создать новый релиз;
#   resume  — продолжить публикацию уже зафиксированной версии.
MODE="new"

case "${1:-}" in
    "")
        ;;
    --resume)
        MODE="resume"
        ;;
    -h|--help)
        cat <<USAGE
Usage: bash scripts/release.sh [--resume]

  (no option)  Create a new release and increment .build_number.
  --resume     Rebuild and publish the version whose .build_number
               commit already exists, without incrementing again.
USAGE
        exit 0
        ;;
    *)
        printf 'ERROR: unknown option: %s\n' "$1" >&2
        exit 2
        ;;
esac

error() {
    printf 'ERROR: %s\n' "$*" >&2
}

fatal() {
    error "$*"
    exit 1
}

# ============================================================
# Проверка необходимых инструментов и файлов
# ============================================================

# CMake читает эти файлы непосредственно из каталога проекта.
[[ -f "$VERSION_FILE" ]] ||
    fatal "VERSION file not found: $VERSION_FILE"

[[ -f "$BUILD_FILE" ]] ||
    fatal ".build_number file not found: $BUILD_FILE"

[[ -f "$SCRIPT_DIR/increment_build.sh" ]] ||
    fatal "increment_build.sh not found"

[[ -f "$SCRIPT_DIR/get_version.sh" ]] ||
    fatal "get_version.sh not found"

for tool in git gh cmake ctest cpack dpkg-deb flock grep mktemp; do
    command -v "$tool" >/dev/null 2>&1 ||
        fatal "Required tool not found: $tool"
done

# GitHub CLI должен быть аутентифицирован.
# В GitHub Actions токен GH_TOKEN передаётся через окружение.
gh auth status >/dev/null 2>&1 ||
    fatal "GitHub CLI is not authenticated. Run 'gh auth login'."

# ============================================================
# Проверка Git-репозитория и основной ветки
# ============================================================

# Определяем корень Git-репозитория и путь к .build_number внутри него.
GIT_ROOT="$(
    git -C "$PROJECT_DIR" rev-parse --show-toplevel 2>/dev/null
)" || fatal "The project is not inside a Git repository."

PROJECT_PREFIX="$(git -C "$PROJECT_DIR" rev-parse --show-prefix)"
BUILD_FILE_GIT_PATH="${PROJECT_PREFIX}.build_number"

GIT_DIR="$(git -C "$GIT_ROOT" rev-parse --absolute-git-dir)"

cd "$GIT_ROOT"

# Используем настроенную в GitHub основную ветку вместо жёстко
# заданного имени master. Это позволит переименовать ветку
# без необходимости менять скрипт.
DEFAULT_BRANCH="$(
    gh repo view --json defaultBranchRef --jq '.defaultBranchRef.name'
)" || fatal "Cannot determine the repository's default branch."

[[ -n "$DEFAULT_BRANCH" ]] ||
    fatal "Default branch name is empty."

CURRENT_BRANCH="$(git branch --show-current)"

[[ "$CURRENT_BRANCH" == "$DEFAULT_BRANCH" ]] ||
    fatal "Release is allowed only from the default branch '$DEFAULT_BRANCH' (current branch: '${CURRENT_BRANCH:-detached HEAD}')."

# ============================================================
# Блокировка параллельного запуска
# ============================================================

# Не допускаем одновременного выполнения нескольких локальных
# процедур релиза, которые могут изменить один и тот же .build_number.
#
# В GitHub Actions дополнительно используется concurrency group
# в конфигурации workflow.
exec 9>"$GIT_DIR/hw01-release.lock"

flock -n 9 ||
    fatal "Another local release process is already running."

# ============================================================
# Проверка рабочего дерева
# ============================================================

# Не разрешаем начинать релиз при наличии локальных изменений,
# включая изменения в индексе Git и неотслеживаемые файлы.
if [[ -n "$(git status --porcelain --untracked-files=normal)" ]]; then
    fatal "Working tree is not clean. Commit, stash, or remove local changes first."
fi

# ============================================================
# Синхронизация с origin
# ============================================================

# Получаем актуальное состояние основной ветки и все теги.
git fetch --prune origin "$DEFAULT_BRANCH"
git fetch --tags origin

REMOTE_BRANCH_REF="refs/remotes/origin/$DEFAULT_BRANCH"

REMOTE_SHA="$(
    git rev-parse --verify "$REMOTE_BRANCH_REF"
)" || fatal "Cannot find origin/$DEFAULT_BRANCH after fetch."

LOCAL_SHA="$(git rev-parse HEAD)"

if [[ "$LOCAL_SHA" != "$REMOTE_SHA" ]]; then

    if git merge-base --is-ancestor "$LOCAL_SHA" "$REMOTE_SHA"; then

        # Локальная ветка отстаёт от origin:
        # обновляем её с помощью fast-forward.
        git merge --ff-only "$REMOTE_BRANCH_REF"

    elif git merge-base --is-ancestor "$REMOTE_SHA" "$LOCAL_SHA"; then

        # Локальная ветка опережает origin. Такое возможно,
        # например, если предыдущая попытка релиза создала коммит
        # с новым .build_number, но не смогла отправить его.
        #
        # В режиме resume разрешаем отправить именно этот коммит.
        if [[ "$MODE" != "resume" ]]; then
            fatal "Local '$DEFAULT_BRANCH' is ahead of origin. Push or inspect it before starting a new release; use 'make release-resume' only for a previous release attempt."
        fi

        PREVIOUS_BUILD_COMMIT="$(
            git log -1 --format=%H -- "$BUILD_FILE_GIT_PATH"
        )"

        PREVIOUS_BUILD_SUBJECT="$(
            git show -s --format=%s "$PREVIOUS_BUILD_COMMIT"
        )"

        if [[ "$LOCAL_SHA" != "$PREVIOUS_BUILD_COMMIT" ||
              "$PREVIOUS_BUILD_SUBJECT" != "Bump build number [skip ci]" ]]; then
            fatal "Local branch is ahead of origin, but HEAD is not the build-number commit from a previous release attempt. Resolve the branch manually."
        fi

        printf 'Pushing the previously created version commit %s...\n' "$LOCAL_SHA"

        git push origin "HEAD:refs/heads/$DEFAULT_BRANCH"
        git fetch origin "$DEFAULT_BRANCH"

    else
        fatal "Local '$DEFAULT_BRANCH' and origin/$DEFAULT_BRANCH have diverged. Reconcile them before releasing."
    fi
fi

# Проверяем, что локальная ветка синхронизирована с origin.
LOCAL_SHA="$(git rev-parse HEAD)"
REMOTE_SHA="$(git rev-parse "$REMOTE_BRANCH_REF")"

[[ "$LOCAL_SHA" == "$REMOTE_SHA" ]] ||
    fatal "Local branch is not synchronized with origin."

if [[ -n "$(git status --porcelain --untracked-files=normal)" ]]; then
    fatal "Working tree is not clean after synchronizing with origin."
fi

# ============================================================
# Подготовка каталога сборки
# ============================================================

# Если BUILD_DIR задан относительным путём, отсчитываем его
# от каталога проекта. Абсолютный путь оставляем без изменений.
if [[ "$BUILD_DIR" = /* ]]; then
    BUILD_DIR_ABS="$BUILD_DIR"
else
    BUILD_DIR_ABS="$PROJECT_DIR/$BUILD_DIR"
fi

# ============================================================
# Состояние релиза и обработка ошибок
# ============================================================

BUILD_NUMBER_CHANGED=0
COMMIT_CREATED=0

CONTENTS_FILE=""
FULL_VERSION=""
TAG=""
COMMIT_SHA=""
BUILD_COMMIT=""

cleanup() {
    local status=$?

    # Запрещаем повторный вызов обработчика.
    trap - EXIT

    # Удаляем временный файл со списком содержимого пакета.
    if [[ -n "$CONTENTS_FILE" && -f "$CONTENTS_FILE" ]]; then
        rm -f -- "$CONTENTS_FILE"
    fi

    # Если ошибка произошла до коммита, восстанавливаем
    # исходное значение .build_number из HEAD.
    if (( status != 0 &&
          BUILD_NUMBER_CHANGED == 1 &&
          COMMIT_CREATED == 0 )); then

        error "Release failed before the version commit; restoring .build_number."

        if git restore \
            --source=HEAD \
            --staged \
            --worktree \
            -- "$BUILD_FILE_GIT_PATH"; then

            printf '%s\n' ".build_number restored to the value in HEAD."
        else
            error "Could not restore .build_number automatically; inspect the working tree."
        fi
    fi

    # После создания коммита номер считается зафиксированным
    # в истории Git и не должен автоматически откатываться.
    if (( status != 0 && COMMIT_CREATED == 1 )); then

        error "The build-number commit already exists and will NOT be reverted."

        if [[ -n "$COMMIT_SHA" ]]; then
            error "Commit: $COMMIT_SHA"
        fi

        if [[ -n "$TAG" ]]; then
            error "Release tag: $TAG"
        fi

        error "Recover this version with: make release-resume"
    fi

    exit "$status"
}

trap cleanup EXIT

# ============================================================
# Увеличение номера сборки
# ============================================================

if [[ "$MODE" == "new" ]]; then

    printf '\n== Increment build number (without committing) ==\n'

    # Устанавливаем флаг до запуска скрипта, чтобы восстановление
    # произошло даже в случае частичной ошибки инкрементирования.
    BUILD_NUMBER_CHANGED=1

    bash "$SCRIPT_DIR/increment_build.sh" \
        --no-commit \
        "$BUILD_FILE"

else

    printf '\n== Resume release using the committed build number ==\n'

    # Находим последний коммит, изменивший .build_number.
    BUILD_COMMIT="$(
        git log -1 --format=%H -- "$BUILD_FILE_GIT_PATH"
    )"

    [[ -n "$BUILD_COMMIT" ]] ||
        fatal "Cannot find a commit that changed .build_number."

    BUILD_COMMIT_SUBJECT="$(
        git show -s --format=%s "$BUILD_COMMIT"
    )"

    [[ "$BUILD_COMMIT_SUBJECT" == "Bump build number [skip ci]" ]] ||
        fatal "The latest .build_number commit is not a release build-number commit. Refusing to resume."
fi

# Получаем полную версию после инкрементирования
# или при восстановлении уже зафиксированной версии.
FULL_VERSION="$(
    bash "$SCRIPT_DIR/get_version.sh" \
        "$VERSION_FILE" \
        "$BUILD_FILE"
)"

TAG="${APP_NAME}-v${FULL_VERSION}"

# ============================================================
# Конфигурация CMake
# ============================================================

printf '\n== Configure Release build (%s) ==\n' "$FULL_VERSION"

cmake -S "$PROJECT_DIR" \
      -B "$BUILD_DIR_ABS" \
      -DCMAKE_BUILD_TYPE=Release \
      -DBUILD_TESTING=ON

# ============================================================
# Сборка
# ============================================================

printf '\n== Build ==\n'

cmake --build "$BUILD_DIR_ABS"

# ============================================================
# Запуск тестов
# ============================================================

printf '\n== Run tests ==\n'

ctest --test-dir "$BUILD_DIR_ABS" --output-on-failure

# ============================================================
# Упаковка
# ============================================================

printf '\n== Remove stale Debian packages ==\n'

mkdir -p "$BUILD_DIR_ABS"

# Удаляем старые .deb, чтобы они случайно не попали
# в новый релиз вместе с только что созданным пакетом.
shopt -s nullglob

OLD_DEB_FILES=("$BUILD_DIR_ABS"/*.deb)

if (( ${#OLD_DEB_FILES[@]} > 0 )); then
    rm -f -- "${OLD_DEB_FILES[@]}"
fi

printf '\n== Package ==\n'

cpack --config "$BUILD_DIR_ABS/CPackConfig.cmake"

# Проверяем, что CPack создал ровно один Debian-пакет.
DEB_FILES=("$BUILD_DIR_ABS"/*.deb)

if (( ${#DEB_FILES[@]} != 1 )); then
    error "Expected exactly one .deb package, found ${#DEB_FILES[@]}:"
    printf '  %s\n' "${DEB_FILES[@]}" >&2
    exit 1
fi

DEB_FILE="${DEB_FILES[0]}"

# ============================================================
# Проверка Debian-пакета
# ============================================================

printf '\n== Verify package ==\n'

# Проверяем, что версия Debian-пакета совпадает
# с ожидаемой версией приложения.
PACKAGE_VERSION="$(
    dpkg-deb --field "$DEB_FILE" Version
)"

if [[ "$PACKAGE_VERSION" != "$FULL_VERSION" ]]; then
    fatal "Package version '$PACKAGE_VERSION' does not match expected version '$FULL_VERSION'."
fi

# Получаем список файлов, входящих в пакет.
CONTENTS_FILE="$(mktemp)"

dpkg-deb --contents "$DEB_FILE" > "$CONTENTS_FILE"

# Google Test и Google Mock не должны попадать в Debian-пакет.
if grep -qiE 'gtest|gmock' "$CONTENTS_FILE"; then
    error "googletest/gmock artifacts found in package: $DEB_FILE"
    exit 1
fi

rm -f -- "$CONTENTS_FILE"
CONTENTS_FILE=""

# ============================================================
# Коммит номера сборки
# ============================================================

if [[ "$MODE" == "new" ]]; then

    # Проверяем, что тег с такой версией ещё не существует.
    if git show-ref --verify --quiet "refs/tags/$TAG"; then
        fatal "Tag '$TAG' already exists locally."
    fi

    REMOTE_TAG="$(git ls-remote origin "refs/tags/$TAG")"

    [[ -z "$REMOTE_TAG" ]] ||
        fatal "Tag '$TAG' already exists on origin."

    printf '\n== Commit build number ==\n'

    # Настраиваем имя и электронную почту GitHub Actions.
    git config user.name "github-actions[bot]"
    git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

    # Добавляем в индекс только файл .build_number.
    git add -- "$BUILD_FILE_GIT_PATH"

    if git diff --cached --quiet -- "$BUILD_FILE_GIT_PATH"; then
        fatal "No .build_number change to commit."
    fi

    # Фиксируем новый номер сборки в Git.
    git commit -m "Bump build number [skip ci]"

    COMMIT_CREATED=1

    BUILD_COMMIT="$(git rev-parse HEAD)"
    COMMIT_SHA="$BUILD_COMMIT"

    printf '\n== Push version commit ==\n'

    # Отправляем коммит в основную ветку.
    git push origin "HEAD:refs/heads/$DEFAULT_BRANCH"

else

    # В режиме resume коммит с номером уже существует.
    # Тег должен указывать именно на этот коммит.
    COMMIT_SHA="$BUILD_COMMIT"

fi

# ============================================================
# Создание или проверка релизного тега
# ============================================================

printf '\n== Create or verify release tag ==\n'

if git show-ref --verify --quiet "refs/tags/$TAG"; then

    # В режиме resume тег мог быть создан при предыдущей попытке.
    # Проверяем, что он указывает на правильный коммит.
    EXISTING_TAG_COMMIT="$(git rev-list -n 1 "$TAG")"

    [[ "$EXISTING_TAG_COMMIT" == "$COMMIT_SHA" ]] ||
        fatal "Tag '$TAG' points to $EXISTING_TAG_COMMIT, expected $COMMIT_SHA."

else

    # Создаём аннотированный тег, указывающий на коммит
    # с обновлённым .build_number.
    git tag -a "$TAG" "$COMMIT_SHA" -m "Release $TAG"

fi

# Отправляем тег в GitHub.
git push origin "refs/tags/$TAG"

# ============================================================
# Публикация GitHub Release
# ============================================================

printf '\n== Publish GitHub Release ==\n'

if [[ "$MODE" == "resume" ]] &&
   gh release view "$TAG" >/dev/null 2>&1; then

    # Предыдущая попытка могла создать GitHub Release,
    # но завершиться ошибкой при загрузке пакета.
    # Повторно загружаем пакет, разрешая заменить файл с тем же именем.
    gh release upload "$TAG" "$DEB_FILE" --clobber

else

    # Создаём GitHub Release и прикрепляем к нему проверенный .deb.
    # --verify-tag запрещает создание релиза без предварительно
    # отправленного в репозиторий тега.
    gh release create "$TAG" "$DEB_FILE" \
        --verify-tag \
        --title "Release $APP_NAME v$FULL_VERSION" \
        --generate-notes

fi

# ============================================================
# Успешное завершение
# ============================================================

printf '\nRelease %s v%s successfully published.\n' \
    "$APP_NAME" "$FULL_VERSION"

printf 'Package: %s\n' "$DEB_FILE"
printf 'Commit:  %s\n' "$COMMIT_SHA"