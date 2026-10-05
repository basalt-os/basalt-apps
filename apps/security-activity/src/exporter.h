// SPDX-License-Identifier: Apache-2.0
#pragma once

#include <QJSValue>
#include <QObject>
#include <QProcess>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

// Signed exports of the activity record. The app does not build the file
// itself: it runs "basalt-ledger export" (the ledger signs the document and
// the command writes it exactly as signed), then "basalt-ledger
// verify-export" against the host's published key, and reports both.
//
// Files go to ~/basalt-exports/ (created 0700): the only place the app's
// SELinux domain may write. No shell is involved; arguments are passed as
// a list.
class Exporter : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString directory READ directory CONSTANT)

public:
    explicit Exporter(QObject *parent = nullptr);

    bool busy() const { return m_busy; }
    QString directory() const;

    // filter: since, until, severity, session, agent, project (strings).
    // callback(result): { ok, path, error, records, firstSeq, lastSeq, keyKind,
    //   keyId, host, chainVerified, verified, verifyOutput }
    Q_INVOKABLE void exportRecords(const QVariantMap &filter, const QJSValue &callback);
    // Check an export file (the one just written, or another).
    Q_INVOKABLE void verifyFile(const QString &path, const QJSValue &callback);

signals:
    void busyChanged();

private:
    void setBusy(bool b);
    void finish(const QJSValue &callback, const QVariantMap &result);
    void runVerify(const QString &path, QVariantMap result, const QJSValue &callback);
    static QVariantMap readExport(const QString &path);

    bool m_busy = false;
};
