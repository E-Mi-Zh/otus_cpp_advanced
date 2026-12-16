cmake_minimum_required(VERSION 3.16)

project(helloworld_cli)

# Читаем номер сборки из файла
set(BUILD_NUMBER_FILE "${CMAKE_SOURCE_DIR}/.build_number")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${BUILD_NUMBER_FILE}")

if(EXISTS "${BUILD_NUMBER_FILE}")
    file(READ "${BUILD_NUMBER_FILE}" BUILD_NUMBER)
    string(STRIP "${BUILD_NUMBER}" BUILD_NUMBER)
else()
    set(BUILD_NUMBER 0)
endif()

# Генерируем version.h из шаблона
configure_file(
    "${CMAKE_SOURCE_DIR}/version.h.in"
    "${CMAKE_BINARY_DIR}/version.h"
    @ONLY
)

add_executable(helloworld_cli main.cpp)

set_target_properties(helloworld_cli PROPERTIES
    CXX_STANDARD 17
    CXX_STANDARD_REQUIRED ON
)

# Добавляем каталог со сгенерированным заголовком в include-пути
target_include_directories(helloworld_cli PRIVATE "${CMAKE_BINARY_DIR}")