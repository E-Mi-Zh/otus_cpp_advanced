cmake_minimum_required(VERSION 3.16)

project(helloworld_cli LANGUAGES CXX)

# Глобальный стандарт C++ для всех целей
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# Читаем номер сборки из файла
set(BUILD_NUMBER_FILE "${CMAKE_CURRENT_SOURCE_DIR}/.build_number")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${BUILD_NUMBER_FILE}")

if(EXISTS "${BUILD_NUMBER_FILE}")
    file(READ "${BUILD_NUMBER_FILE}" BUILD_NUMBER)
    string(STRIP "${BUILD_NUMBER}" BUILD_NUMBER)
else()
    set(BUILD_NUMBER 0)
endif()

# Защита от пустого или нечислового значения
if(NOT BUILD_NUMBER MATCHES "^[0-9]+$")
    set(BUILD_NUMBER 0)
endif()

# Генерируем version.h из шаблона
configure_file(
    "${CMAKE_CURRENT_SOURCE_DIR}/version.h.in"
    "${CMAKE_BINARY_DIR}/version.h"
    @ONLY
)

add_executable(helloworld_cli main.cpp)

add_library(hw1_lib STATIC lib.cpp)
# Добавляем каталог со сгенерированным заголовком в include-пути (PUBLIC — для всех, кто линкуется)
target_include_directories(hw1_lib PUBLIC "${CMAKE_BINARY_DIR}")

# Линкуем с библиотекой
target_link_libraries(helloworld_cli PRIVATE hw1_lib)

# Тесты: include(CTest) сам объявляет option(BUILD_TESTING) и вызывает enable_testing()
include(CTest)
if(BUILD_TESTING)
    add_subdirectory(${CMAKE_CURRENT_SOURCE_DIR}/../googletest ${CMAKE_BINARY_DIR}/googletest)

    add_executable(hw1_tests test_version.cpp)
    target_link_libraries(hw1_tests PRIVATE hw1_lib GTest::gtest_main)

    include(GoogleTest)
    gtest_discover_tests(hw1_tests)
endif()

# Куда установить бинарник при установке пакета
install(TARGETS helloworld_cli RUNTIME DESTINATION bin)

# --- CPack: настройка .deb ---
set(CPACK_PACKAGE_NAME "helloworld-cli")
set(CPACK_PACKAGE_VENDOR "Your Name")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "Hello World CLI with build number")
set(CPACK_PACKAGE_CONTACT "Your Name <you@example.com>")

# Версия пакета = 0.0.<BUILD_NUMBER>
set(CPACK_PACKAGE_VERSION_MAJOR "0")
set(CPACK_PACKAGE_VERSION_MINOR "0")
set(CPACK_PACKAGE_VERSION_PATCH "${BUILD_NUMBER}")

# Обязательные поля Debian
set(CPACK_DEBIAN_PACKAGE_MAINTAINER "e.mi.zh <e.mi.zh@yandex.ru>")

# Автоматически вычислить зависимости (нужен dpkg-shlibdeps, есть на ubuntu-latest)
set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS ON)

# Стандартное имя файла: helloworld-cli_0.0.2_amd64.deb
set(CPACK_DEBIAN_FILE_NAME DEB-DEFAULT)

set(CPACK_GENERATOR "DEB")
include(CPack)