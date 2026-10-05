// SPDX-License-Identifier: Apache-2.0
//
// Security and Activity: the security state of this computer in plain
// language, and the activity record of what agents, the assistant,
// administrators and the system did. A Basalt OS desktop app; it reads,
// and anything that would change the system goes through the shell's
// confirmation sheet.
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QtQml/qqmlextensionplugin.h>

#include "appinfo.h"

Q_IMPORT_QML_PLUGIN(Basalt_UiPlugin)

int main(int argc, char *argv[])
{
    // The QML engine's interpreter, no JIT: the app's SELinux domain gives
    // no writable and executable memory (and the app does not need the speed).
    if (!qEnvironmentVariableIsSet("QV4_FORCE_INTERPRETER"))
        qputenv("QV4_FORCE_INTERPRETER", "1");
    // No QML disk cache in the home directory: the QML is compiled into the
    // binary, and the app writes nothing but its exports.
    qputenv("QML_DISABLE_DISK_CACHE", "1");
    QGuiApplication app(argc, argv);
    app.setOrganizationName(QStringLiteral("Basalt OS"));
    app.setOrganizationDomain(QStringLiteral("basalt-os.org"));
    app.setApplicationName(QStringLiteral("basalt-security-activity"));
    app.setDesktopFileName(QStringLiteral("org.basalt_os.SecurityActivity"));
    app.setWindowIcon(QIcon::fromTheme(QStringLiteral("org.basalt_os.SecurityActivity")));
    // The app draws its own controls from the shell's tokens.
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    Basalt::installTranslations(app, {QStringLiteral("basalt-apps-shared"), QStringLiteral("basalt-security-activity")});
    app.setApplicationDisplayName(QCoreApplication::translate("Main", "Security and Activity"));

    QQmlApplicationEngine engine;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); },
                     Qt::QueuedConnection);
    engine.loadFromModule("BasaltSecurityActivity", "Main");
    return app.exec();
}
