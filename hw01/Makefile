# BUILD_DIR — каталог сборки. Можно переопределить: make debug BUILD_DIR=build-dbg
BUILD_DIR ?= build

# Файл-счётчик номера сборки.
BUILD_NUMBER_FILE ?= .build_number

# .PHONY говорит Make, что это не файлы, а команды.
# Без .PHONY Make может решить, что цель уже «выполнена», если есть файл с таким именем.
.PHONY: debug release clean help test package

# Цель по умолчанию: `make` без аргументов запустит help.
.DEFAULT_GOAL := help

# help использует соглашение: строка с "## описание" после цели попадает в справку.
# awk читает все makefile-ы ($(MAKEFILE_LIST)), режет строки по ":.*?## "
# и печатает имя цели и описание.
help: ## Показать эту справку
	@echo "Usage: make <target>"
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z_-]+:.*?## / {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

# Debug-сборка без увеличения номера.
# BUILD_TESTING=OFF — тесты и googletest не собираются (быстрее).
debug: ## Собрать Debug без увеличения номера сборки
	cmake -S . -B $(BUILD_DIR) -DCMAKE_BUILD_TYPE=Debug -DBUILD_TESTING=OFF
	cmake --build $(BUILD_DIR)

# Release-сборка: сначала увеличиваем номер (скрипт также коммитит и пушит),
# затем конфигурируем и собираем. BUILD_TESTING=OFF — тесты в релиз не нужны.
release: ## Увеличить номер сборки, собрать Release, прогнать тесты, создать тег и GitHub Release
	@test "$$(git rev-parse --abbrev-ref HEAD)" = "master" || { \
		echo "ERROR: релиз разрешён только с ветки master (текущая: $$(git rev-parse --abbrev-ref HEAD))." >&2; \
		exit 1; \
	}
	@command -v gh >/dev/null 2>&1 || { \
		echo "ERROR: gh (GitHub CLI) не установлен. Установите: https://cli.github.com/" >&2; \
		exit 1; \
	}
	@gh auth status >/dev/null 2>&1 || { \
		echo "ERROR: gh не аутентифицирован. Выполните: gh auth login" >&2; \
		exit 1; \
	}
	@test -z "$$(git status --porcelain)" || { \
		echo "ERROR: рабочее дерево грязное. Закоммитьте или спрячьте изменения (git stash) перед релизом." >&2; \
		exit 1; \
	}
	git fetch origin
	git pull --ff-only
	./scripts/increment_build.sh $(BUILD_NUMBER_FILE)
	cmake -S . -B $(BUILD_DIR) -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=ON
	cmake --build $(BUILD_DIR)
	ctest --test-dir $(BUILD_DIR) --output-on-failure
	cpack --config $(BUILD_DIR)/CPackConfig.cmake
	@FULL_VER=$$(./scripts/get_version.sh VERSION $(BUILD_NUMBER_FILE)); \
	TAG="$(APP_NAME)-v$$FULL_VER"; \
	git tag -a "$$TAG" -m "Release $$TAG"; \
	git push origin "$$TAG"; \
	gh release create "$$TAG" ./$(BUILD_DIR)/*.deb --title "Release $(APP_NAME) v$$FULL_VER" --generate-notes

clean: ## Удалить каталог сборки
	rm -rf $(BUILD_DIR)

# Тесты: конфигурируем с BUILD_TESTING=ON, собираем только цель hw01_tests
# (не весь проект), затем запускаем ctest.
test: ## Собрать и запустить тесты
	cmake -S . -B $(BUILD_DIR) -DCMAKE_BUILD_TYPE=Debug -DBUILD_TESTING=ON
	cmake --build $(BUILD_DIR) --target hw01_tests
	ctest --test-dir $(BUILD_DIR) --output-on-failure

# Упаковка .deb без увеличения номера — удобно для локальной проверки CPack.
package: ## Собрать Release и упаковать в .deb (без инкремента номера)
	cmake -S . -B $(BUILD_DIR) -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
	cmake --build $(BUILD_DIR)
	cpack --config $(BUILD_DIR)/CPackConfig.cmake