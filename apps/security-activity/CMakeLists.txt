# Security and Activity (basalt-security-activity).
qt_add_executable(basalt-security-activity src/main.cpp)

set_source_files_properties(
    qml/Fmt.qml qml/Items.qml qml/Words.qml qml/Ledger.qml qml/SecurityStatus.qml
    PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(basalt-security-activity
    URI BasaltSecurityActivity
    VERSION 1.0
    OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/qml/BasaltSecurityActivity"
    QML_FILES
        qml/Main.qml
        qml/Fmt.qml
        qml/Items.qml
        qml/Words.qml
        qml/Ledger.qml
        qml/SecurityStatus.qml
        qml/SecurityPage.qml
        qml/SecurityCard.qml
        qml/ItemDetail.qml
        qml/ProposalButton.qml
        qml/ActivityPage.qml
        qml/RecordRow.qml
        qml/RecordDetail.qml
        qml/ExportSheet.qml
    SOURCES
        src/exporter.h src/exporter.cpp
)

target_include_directories(basalt-security-activity PRIVATE src)
target_link_libraries(basalt-security-activity PRIVATE
    Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2
    basalt_ui basalt_uiplugin)

qt_add_translations(basalt-security-activity
    SOURCE_TARGETS basalt-security-activity
    TS_FILES i18n/basalt-security-activity_pt_BR.ts
    PLURALS_TS_FILE i18n/basalt-security-activity_en.ts
    RESOURCE_PREFIX /i18n
    LUPDATE_OPTIONS -no-obsolete -locations none)

# The program in libexec (its SELinux entry point); the command in bin
# starts it through the shared launcher.
install(TARGETS basalt-security-activity RUNTIME DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/basalt-apps)
install(PROGRAMS data/basalt-security-activity DESTINATION ${CMAKE_INSTALL_BINDIR})
install(PROGRAMS ${PROJECT_SOURCE_DIR}/shared/launch/basalt-app-launch DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/basalt-apps)
install(FILES data/org.basalt_os.SecurityActivity.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES data/org.basalt_os.SecurityActivity.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES data/org.basalt_os.SecurityActivity.metainfo.xml DESTINATION ${CMAKE_INSTALL_DATADIR}/metainfo)
