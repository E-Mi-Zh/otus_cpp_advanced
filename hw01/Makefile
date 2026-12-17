# Имя приложения и каталога проекта.
APP_NAME ?= hw01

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
release: ## Увеличить номер сборки, собрать Release, прогнать тесты и создать GitHub Release
	@set -euo pipefail; \
	# Проверяем, что релиз разрешён только из master.
	test "$$(git rev-parse --abbrev-ref HEAD)" = "master" || { \
		echo "ERROR: релиз разрешён только с ветки master." >&2; \
		exit 1; \
	}; \
	command -v gh >/dev/null 2>&1 || { \
		echo "ERROR: gh (GitHub CLI) не установлен." >&2; \
		exit 1; \
	}; \
	gh auth status >/dev/null 2>&1 || { \
		echo "ERROR: gh не аутентифицирован. Выполните: gh auth login." >&2; \
		exit 1; \
	}; \
	test -z "$$(git status --porcelain)" || { \
		echo "ERROR: рабочее дерево грязное. Закоммитьте или спрячьте изменения." >&2; \
		exit 1; \
	}; \
	# Синхронизируемся с origin до начала инкрементирования. \
	git fetch origin; \
	git pull --ff-only; \
	BUILD_FILE="$(BUILD_NUMBER_FILE)"; \
	# При ошибке до коммита возвращаем .build_number к HEAD. \
	# Если коммит уже создан, HEAD содержит новое значение, поэтому \
	# восстановление не отменит успешно зафиксированный номер. \
	cleanup() { \
		STATUS=$$?; \
		trap - EXIT; \
		if [ "$$STATUS" -ne 0 ]; then \
			echo "ERROR: релиз завершился с ошибкой. Проверяем .build_number..." >&2; \
			git restore --source=HEAD --staged --worktree -- "$$BUILD_FILE" || true; \
		fi; \
		exit "$$STATUS"; \
	}; \
	trap cleanup EXIT; \
	# Увеличиваем номер, но пока не коммитим и не отправляем его. \
	./scripts/increment_build.sh --no-commit "$$BUILD_FILE"; \
	# Конфигурируем Release-сборку с тестами. \
	cmake -S . -B "$(BUILD_DIR)" -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=ON; \
	# Собираем приложение и тесты. \
	cmake --build "$(BUILD_DIR)"; \
	# Проверяем работоспособность. \
	ctest --test-dir "$(BUILD_DIR)" --output-on-failure; \
	# Создаём Debian-пакет. \
	cpack --config "$(BUILD_DIR)/CPackConfig.cmake"; \
	# Проверяем содержимое пакета. \
	dpkg -c "$(BUILD_DIR)"/*.deb; \
	if dpkg -c "$(BUILD_DIR)"/*.deb | grep -qiE 'gtest|gmock'; then \
		echo "ERROR: googletest/gmock artifacts found in package!" >&2; \
		exit 1; \
	fi; \
	# Получаем версию ПОСЛЕ инкрементирования. \
	FULL_VER="$$(./scripts/get_version.sh VERSION "$$BUILD_FILE")"; \
	TAG="$(APP_NAME)-v$$FULL_VER"; \
	# Все проверки пройдены. Теперь фиксируем новый номер в Git. \
	./scripts/commit_build.sh "$$BUILD_FILE"; \
	# Тег должен указывать на коммит с обновлённым .build_number. \
	COMMIT_SHA="$$(git rev-parse HEAD)"; \
	git tag -a "$$TAG" "$$COMMIT_SHA" -m "Release $$TAG"; \
	git push origin "$$TAG"; \
	# Публикуем GitHub Release с готовым .deb. \
	gh release create "$$TAG" "$(BUILD_DIR)"/*.deb \
		--title "Release $(APP_NAME) v$$FULL_VER" \
		--generate-notes; \
	echo "Release $(APP_NAME) v$$FULL_VER successfully published."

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