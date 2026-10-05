// SPDX-License-Identifier: Apache-2.0
#pragma once

#include <QByteArray>
#include <QJSValue>
#include <QLocalSocket>
#include <QObject>
#include <QQueue>
#include <QTimer>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

// A client for the local JSON line APIs of Basalt OS services (one JSON
// request per line, one JSON reply per line): basalt-ledger, the security
// status helper and the shell daemon.
//
// Two reply styles exist. The ledger and the status helper answer in
// order (useIds false); the shell daemon echoes an "id" and also sends
// events without one (useIds true; events arrive as message()).
//
// QML calls call({op: "status"}, function (reply) { }); the callback
// always runs exactly once, with {ok: false, error: "the reason"} when the
// service is not reachable. Nothing here can do more than the service lets
// the caller do: the services check the peer's uid and SELinux context
// themselves.
class LineSocket : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(bool useIds READ useIds WRITE setUseIds NOTIFY useIdsChanged)
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)
    // Requests sent right after each connection (the shell's "hello").
    Q_PROPERTY(QVariantList greeting READ greeting WRITE setGreeting NOTIFY greetingChanged)

public:
    explicit LineSocket(QObject *parent = nullptr);
    ~LineSocket() override;

    QString path() const { return m_path; }
    void setPath(const QString &p);
    bool useIds() const { return m_useIds; }
    void setUseIds(bool v);
    bool connected() const { return m_sock.state() == QLocalSocket::ConnectedState; }
    QString lastError() const { return m_lastError; }
    QVariantList greeting() const { return m_greeting; }
    void setGreeting(const QVariantList &g);

    // Send a request; callback(reply) runs once.
    Q_INVOKABLE void call(const QVariantMap &request, const QJSValue &callback = QJSValue());
    // Drop the connection (the next call reconnects).
    Q_INVOKABLE void reset();

signals:
    void pathChanged();
    void useIdsChanged();
    void connectedChanged();
    void lastErrorChanged();
    void greetingChanged();
    // A line that answers no request (shell events).
    void message(const QVariantMap &message);

private:
    struct Pending {
        qint64 id = 0;
        QJSValue callback;
    };

    void ensureConnected();
    void onConnected();
    void onReadyRead();
    void onError(QLocalSocket::LocalSocketError);
    void onDisconnected();
    void failAll(const QString &error);
    void deliver(Pending p, const QVariantMap &reply);
    void writeLine(QVariantMap request, bool track, const QJSValue &callback);
    void setLastError(const QString &e);

    QLocalSocket m_sock;
    QString m_path;
    bool m_useIds = false;
    QString m_lastError;
    QVariantList m_greeting;
    QByteArray m_buf;
    // Waiting for the connection, then for the reply.
    QQueue<QPair<QVariantMap, QJSValue>> m_unsent;
    QList<Pending> m_inflight;
    qint64 m_nextId = 1;
    QTimer m_connectTimeout;
};
