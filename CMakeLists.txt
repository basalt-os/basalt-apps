# Basalt OS desktop apps: Qt 6 QML front ends sharing the shell's design
# tokens (shared/ui, the Basalt.Ui QML module). Go helpers are built by
# the Makefile, not by CMake.
cmake_minimum_required(VERSION 3.21)

file(READ "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" BASALT_APPS_VERSION)
string(STRIP "${BASALT_APPS_VERSION}" BASALT_APPS_VERSION)
project(basalt-apps VERSION ${BASALT_APPS_VERSION} LANGUAGES CXX)

include(GNUInstallDirs)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 LinguistTools)
qt_standard_project_setup(REQUIRES 6.8
    I18N_SOURCE_LANGUAGE en
    I18N_TRANSLATED_LANGUAGES pt_BR)

# QML modules of the build tree, for qmllint and tests.
set(QML_IMPORT_PATH "${CMAKE_BINARY_DIR}/qml" CACHE STRING "" FORCE)

add_subdirectory(shared/ui)
add_subdirectory(apps/security-activity)
