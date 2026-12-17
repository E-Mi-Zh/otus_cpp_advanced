cmake_minimum_required(VERSION 3.16)

# --- Версия MAJOR.MINOR ---
# Файл VERSION лежит рядом с CMakeLists.txt и содержит строку вида "0.0".
# Это единый источник истины для MAJOR и MINOR; номер сборки (PATCH)
# по-прежнему берётся из .build_number.
set(VERSION_FILE "${CMAKE_CURRENT_SOURCE_DIR}/VERSION")

# CMAKE_CONFIGURE_DEPENDS: если VERSION изменился, CMake перезапустит
# конфигурацию при следующей сборке — иначе cmake --build не заметит правку.
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${VERSION_FILE}")

if(EXISTS "${VERSION_FILE}")
    file(READ "${VERSION_FILE}" VERSION_STRING)
    # Убираем пробелы и переводы строк, которые могут быть в файле.
    string(STRIP "${VERSION_STRING}" VERSION_STRING)
    # Разбиваем "0.0" на список ["0", "0"] и берём MAJOR и MINOR.
    string(REPLACE "." ";" VERSION_LIST "${VERSION_STRING}")
    list(GET VERSION_LIST 0 VERSION_MAJOR)
    list(GET VERSION_LIST 1 VERSION_MINOR)
else()
    # Если файла ещё нет — считаем версию 0.0.
    set(VERSION_MAJOR 0)
    set(VERSION_MINOR 0)
endif()

# Защита от нечислового содержимого: если в VERSION окажется "abc",
# MAJOR/MINOR не должны попасть в версию пакета и version.h.
if(NOT VERSION_MAJOR MATCHES "^[0-9]+$")
    set(VERSION_MAJOR 0)
endif()
if(NOT VERSION_MINOR MATCHES "^[0-9]+$")
    set(VERSION_MINOR 0)
endif()

# LANGUAGES CXX — явно указываем, что проект только на C++.
# Без этого CMake по умолчанию ищет и C-компилятор, что нам не нужно.
# VERSION передаём в project(), чтобы CMake знал MAJOR.MINOR
# (это создаёт PROJECT_VERSION и hw01_VERSION, удобно для дальнейшего).
project(hw01 VERSION ${VERSION_MAJOR}.${VERSION_MINOR} LANGUAGES CXX)

# Задаём стандарт C++ глобально для всех целей (библиотек и исполняемых файлов).
# CMAKE_CXX_EXTENSIONS OFF — отключает GNU-расширения, чтобы код был переносимым.
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# --- Номер сборки ---
# Файл .build_number лежит рядом с CMakeLists.txt и содержит одно число.
# Его увеличивает скрипт increment_build.sh (локально или в CI).
set(BUILD_NUMBER_FILE "${CMAKE_CURRENT_SOURCE_DIR}/.build_number")

# CMAKE_CONFIGURE_DEPENDS говорит CMake: «если этот файл изменился,
# перезапусти конфигурацию при следующей сборке». Без этой строки
# cmake --build не заметит, что номер изменился.
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${BUILD_NUMBER_FILE}")

if(EXISTS "${BUILD_NUMBER_FILE}")
    file(READ "${BUILD_NUMBER_FILE}" BUILD_NUMBER)
    # string(STRIP) убирает пробелы и переводы строк, которые могут быть в файле.
    string(STRIP "${BUILD_NUMBER}" BUILD_NUMBER)
else()
    # Если файла ещё нет — считаем номер нулевым.
    set(BUILD_NUMBER 0)
endif()

# Защита от пустого или нечислового содержимого.
# Если в файле окажется, например, "abc" или пустая строка,
# версия пакета стала бы "0.0." — Debian такую версию не примет.
if(NOT BUILD_NUMBER MATCHES "^[0-9]+$")
    set(BUILD_NUMBER 0)
endif()

# configure_file берёт шаблон version.h.in и заменяет в нём @BUILD_NUMBER@
# на значение переменной BUILD_NUMBER, а @VERSION_MAJOR@/@VERSION_MINOR@ —
# на MAJOR/MINOR из файла VERSION. Результат пишется в build/version.h.
# @ONLY — заменять только @ПЕРЕМЕННЫЕ@, не трогая ${...}.
configure_file(
    "${CMAKE_CURRENT_SOURCE_DIR}/version.h.in"
    "${CMAKE_BINARY_DIR}/version.h"
    @ONLY
)

add_executable(helloworld_cli main.cpp)

# Логику выносим в отдельную статическую библиотеку.
# Это нужно, чтобы тесты могли линковаться с ней, не завися от main.cpp.
add_library(hw01_lib STATIC lib.cpp)

# PUBLIC — значит, путь к сгенерированному version.h будет доступен
# не только самой hw01_lib, но и всем, кто с ней линкуется (helloworld_cli, hw01_tests).
target_include_directories(hw01_lib PUBLIC "${CMAKE_BINARY_DIR}")

target_link_libraries(helloworld_cli PRIVATE hw01_lib)

# --- Тесты ---
# include(CTest) сам объявляет option(BUILD_TESTING) со значением ON
# и вызывает enable_testing(). Переключать можно так:
#   cmake -S . -B build -DBUILD_TESTING=OFF
include(CTest)
if(BUILD_TESTING)
    # googletest по умолчанию устанавливает свои библиотеки и заголовки
    # в /usr/local (INSTALL_GTEST=ON). Нам это не нужно: иначе они попадут
    # в .deb-пакет. Отключаем установку.
    set(INSTALL_GTEST OFF CACHE BOOL "Disable installation of googletest" FORCE)

    # googletest лежит ВНЕ дерева нашего проекта (../googletest),
    # поэтому CMake требует явно указать бинарный каталог — второй аргумент.
    add_subdirectory(${CMAKE_CURRENT_SOURCE_DIR}/../googletest ${CMAKE_BINARY_DIR}/googletest)

    add_executable(hw01_tests test_version.cpp)
    target_link_libraries(hw01_tests PRIVATE hw01_lib GTest::gtest_main)

    # gtest_discover_tests автоматически находит все TEST(...) в бинарнике
    # и регистрирует их в CTest, чтобы ctest мог их запускать.
    include(GoogleTest)
    gtest_discover_tests(hw01_tests)
endif()

# Указываем, что установить при `make install` / сборке пакета.
# Без install() пакет .deb будет пустым.
install(TARGETS helloworld_cli RUNTIME DESTINATION bin)

# --- CPack: настройка .deb ---
# CPack — встроенный в CMake инструмент упаковки. Переменные ниже
# читаются модулем CPack при include(CPack) и попадают в метаданные пакета.
set(CPACK_PACKAGE_NAME "helloworld")
set(CPACK_PACKAGE_VENDOR "e.mi.zh")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "Hello World CLI with build number")
set(CPACK_PACKAGE_CONTACT "e.mi.zh <e.mi.zh@yandex.ru>")

# Версия пакета = MAJOR.MINOR.<BUILD_NUMBER>. MAJOR/MINOR берутся из VERSION,
# PATCH — из .build_number. Именно отсюда берётся версия в имени .deb.
set(CPACK_PACKAGE_VERSION_MAJOR "${VERSION_MAJOR}")
set(CPACK_PACKAGE_VERSION_MINOR "${VERSION_MINOR}")
set(CPACK_PACKAGE_VERSION_PATCH "${BUILD_NUMBER}")

# Обязательное поле для Debian-пакета.
set(CPACK_DEBIAN_PACKAGE_MAINTAINER "e.mi.zh <e.mi.zh@yandex.ru>")

# SHLIBDEPS ON — CPack сам вызовет dpkg-shlibdeps и пропишет зависимости
# от системных библиотек (libc6, libstdc++6 и т.д.) в поле Depends.
set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS ON)

# DEB-DEFAULT — стандартное имя файла: helloworld-cli_0.0.2_amd64.deb
set(CPACK_DEBIAN_FILE_NAME DEB-DEFAULT)

# Явно указываем, куда CPack кладёт готовый .deb.
# Без этого при запуске `cpack --config ...` из другого каталога
# пакет может оказаться в текущем рабочем каталоге, а не в build/.
set(CPACK_PACKAGE_DIRECTORY "${CMAKE_BINARY_DIR}")

set(CPACK_GENERATOR "DEB")

# include(CPack) должен идти ПОСЛЕ всех set(CPACK_...).
# Он генерирует CPackConfig.cmake в build/, который потом использует cpack.
include(CPack)