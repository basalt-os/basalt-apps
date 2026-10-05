// SPDX-License-Identifier: Apache-2.0
#pragma once

#include <QGuiApplication>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QtQml/qqmlregistration.h>

namespace Basalt {

// Load the translation catalogs for the person's language (QLocale's UI
// languages, from LANGUAGE, LC_ALL, LC_MESSAGES or LANG) from the
// application's resources (:/i18n/<catalog>_<lang>.qm). English is the
// source language and needs no catalog. Returns the language loaded, or
// an empty string when the app runs in English.
QString installTranslations(QGuiApplication &app, const QStringList &catalogs);

} // namespace Basalt

// Facts about the running app for QML: language, paths of the local
// service sockets.
class AppInfo : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    // True when the UI runs translated (not English): the app then shows
    // its own translated sentences instead of the services' English text.
    Q_PROPERTY(bool translated READ translated CONSTANT)
    Q_PROPERTY(QString language READ language CONSTANT)
    Q_PROPERTY(QString shellSocket READ shellSocket CONSTANT)
    Q_PROPERTY(QString homeDir READ homeDir CONSTANT)
    Q_PROPERTY(QString version READ version CONSTANT)

public:
    explicit AppInfo(QObject *parent = nullptr);

    static void setTranslatedLanguage(const QString &lang);
    bool translated() const;
    QString language() const;
    QString shellSocket() const;
    QString homeDir() const;
    QString version() const;

    // Text for the clipboard (paths, record ids).
    Q_INVOKABLE void copyText(const QString &text) const;
    // ~/x for paths in the home directory, for display.
    Q_INVOKABLE QString displayPath(const QString &path) const;
};
