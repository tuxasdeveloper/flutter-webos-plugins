# Copyright (c) 2026 Tux Developer
# SPDX-License-Identifier: Apache-2.0
cmake_minimum_required(VERSION 3.16)
project(webos-flutter-luna VERSION 1.0.0 LANGUAGES C)

include(GNUInstallDirs)
find_package(PkgConfig REQUIRED)
pkg_check_modules(LS2 REQUIRED IMPORTED_TARGET luna-service2 glib-2.0)

add_library(webos-flutter-luna SHARED webos_flutter_luna.c)
set_target_properties(webos-flutter-luna PROPERTIES
    C_STANDARD 11 C_VISIBILITY_PRESET hidden
    VERSION ${PROJECT_VERSION} SOVERSION ${PROJECT_VERSION_MAJOR})
target_compile_options(webos-flutter-luna PRIVATE -Wall -Wextra)
target_link_libraries(webos-flutter-luna PRIVATE PkgConfig::LS2)
install(TARGETS webos-flutter-luna LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR})
