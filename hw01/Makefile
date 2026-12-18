SHELL := /bin/bash

# Имя приложения и каталога проекта.
APP_NAME ?= hw01

# BUILD_DIR — каталог сборки. Можно переопределить: make debug BUILD_DIR=build-dbg
BUILD_DIR ?= build

# .PHONY говорит Make, что это не файлы, а команды.
# Без .PHONY Make может решить, что цель уже «выполнена», если есть файл с таким именем.
.PHONY: debug release release-resume clean help test package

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

# Новый релиз.
#
# Вся процедура реализована в scripts/release.sh.
# Скрипт используется как локально, так и в GitHub Actions.
#
# Номер сначала увеличивается локально без коммита.
# Затем выполняются сборка, тесты, упаковка и проверка .deb.
# Только после успешного завершения этих этапов номер коммитится
# и отправляется в репозиторий, создаётся тег и публикуется релиз.
#
# При ошибке до создания коммита .build_number восстанавливается.
release: ## Собрать, протестировать и опубликовать новый GitHub Release
	APP_NAME="$(APP_NAME)" BUILD_DIR="$(BUILD_DIR)" bash ./scripts/release.sh

# Восстановление ранее начатого релиза.
#
# Используется, если .build_number уже закоммичен, но публикация
# GitHub Release не завершилась успешно.
#
# Номер сборки повторно не увеличивается.
# Скрипт использует уже зафиксированную версию, проверяет существующий
# коммит и тег, собирает пакет и завершает публикацию.
release-resume: ## Повторить публикацию уже зафиксированной версии
	APP_NAME="$(APP_NAME)" BUILD_DIR="$(BUILD_DIR)" bash ./scripts/release.sh --resume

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