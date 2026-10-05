// SPDX-License-Identifier: Apache-2.0
#include "appinfo.h"

#include <QClipboard>
#include <QDir>
#include <QLocale>
#include <QTranslator>

#ifndef BASALT_APPS_VERSION
#define BASALT_APPS_VERSION "dev"
#endif

namespace {
QString g_language;
}

namespace {
// Load one catalog per name for a language; true when any loaded.
bool loadCatalogs(QGuiApplication &app, const QLocale &locale, const QStringList &catalogs)
{
    bool any = false;
    for (const QString &name : catalogs) {
        auto *t = new QTranslator(&app);
        // QTranslator::load tries pt_BR, then pt, from the locale.
        if (t->load(locale, name, QStringLiteral("_"), QStringLiteral(":/i18n"))) {
            app.installTranslator(t);
            any = true;
        } else {
            delete t;
        }
    }
    return any;
}
} // namespace

QString Basalt::installTranslations(QGuiApplication &app, const QStringList &catalogs)
{
    const QLocale locale;
    for (const QString &lang : locale.uiLanguages()) {
        if (lang.startsWith(QLatin1String("en"))) {
            // The source language: its catalog holds only the plural forms
            // ("1 record", "2 records").
            loadCatalogs(app, QLocale(QLocale::English), catalogs);
            return QString();
        }
        if (loadCatalogs(app, QLocale(lang), catalogs)) {
            AppInfo::setTranslatedLanguage(lang);
            return lang;
        }
    }
    loadCatalogs(app, QLocale(QLocale::English), catalogs);
    return QString();
}

AppInfo::AppInfo(QObject *parent)
    : QObject(parent)
{
}

void AppInfo::setTranslatedLanguage(const QString &lang)
{
    g_language = lang;
}

bool AppInfo::translated() const
{
    return !g_language.isEmpty();
}

QString AppInfo::language() const
{
    return g_language.isEmpty() ? QStringLiteral("en") : g_language;
}

QString AppInfo::shellSocket() const
{
    // Same rules as the shell daemon (basalt-shell DefaultSocket).
    const QString env = qEnvironmentVariable("BASALT_SHELL_SOCKET");
    if (!env.isEmpty())
        return env;
    QString dir = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (dir.isEmpty())
        return QString();
    return dir + QStringLiteral("/basalt-shell/shell.sock");
}

QString AppInfo::homeDir() const
{
    return QDir::homePath();
}

QString AppInfo::version() const
{
    return QStringLiteral(BASALT_APPS_VERSION);
}

void AppInfo::copyText(const QString &text) const
{
    if (QClipboard *c = QGuiApplication::clipboard())
        c->setText(text);
}

QString AppInfo::displayPath(const QString &path) const
{
    const QString home = QDir::homePath();
    if (path == home)
        return QStringLiteral("~");
    if (path.startsWith(home + QLatin1Char('/')))
        return QStringLiteral("~") + path.mid(home.size());
    return path;
}
