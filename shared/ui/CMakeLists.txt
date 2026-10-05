# Basalt.Ui: the shared QML module of the Basalt apps (theme tokens from the
# shell, controls, the local socket client). A static module linked into
# each app, with its own translation catalog (basalt-apps-shared).
qt_add_library(basalt_ui STATIC)

set_source_files_properties(Theme.qml ShellActions.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(basalt_ui
    URI Basalt.Ui
    VERSION 1.0
    OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/qml/Basalt/Ui"
    QML_FILES
        Theme.qml
        ShellActions.qml
        Txt.qml
        Icon.qml
        Btn.qml
        Card.qml
        Chip.qml
        StatusBadge.qml
        SearchField.qml
        Sheet.qml
        FactRow.qml
        Banner.qml
        NavItem.qml
    SOURCES
        linesocket.h linesocket.cpp
        appinfo.h appinfo.cpp
)

target_compile_definitions(basalt_ui PRIVATE BASALT_APPS_VERSION="${PROJECT_VERSION}")
target_include_directories(basalt_ui PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(basalt_ui PUBLIC Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2)

qt_add_translations(basalt_ui
    SOURCE_TARGETS basalt_ui
    TS_FILES i18n/basalt-apps-shared_pt_BR.ts
    PLURALS_TS_FILE i18n/basalt-apps-shared_en.ts
    RESOURCE_PREFIX /i18n
    LUPDATE_OPTIONS -no-obsolete -locations none)
