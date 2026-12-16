BUILD_DIR ?= build
BUILD_NUMBER_FILE ?= .build_number

.PHONY: debug release clean help test

.DEFAULT_GOAL := help

help: ## Показать эту справку
	$(info Usage: make <target>)
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z_-]+:.*?## / {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

debug: ## Собрать Debug без увеличения номера сборки
	cmake -S . -B $(BUILD_DIR) -DCMAKE_BUILD_TYPE=Debug -DBUILD_TESTING=OFF
	cmake --build $(BUILD_DIR)

release: ## Увеличить номер сборки и собрать Release
	./scripts/increment_build.sh $(BUILD_NUMBER_FILE)
	cmake -S . -B $(BUILD_DIR) -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
	cmake --build $(BUILD_DIR)

clean: ## Удалить каталог сборки
	rm -rf $(BUILD_DIR)

test: ## Собрать и запустить тесты
	cmake -S . -B $(BUILD_DIR) -DCMAKE_BUILD_TYPE=Debug -DBUILD_TESTING=ON
	cmake --build $(BUILD_DIR) --target hw1_tests
	ctest --test-dir $(BUILD_DIR) --output-on-failure
