// SPDX-License-Identifier: Apache-2.0
#include "linesocket.h"

#include <QJSEngine>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlEngine>

namespace {
// A ledger query can be large (up to the 1000 records the app asks for);
// anything beyond this is not a reply the app wants.
constexpr qsizetype MaxLine = 64 * 1024 * 1024;
}

LineSocket::LineSocket(QObject *parent)
    : QObject(parent)
{
    connect(&m_sock, &QLocalSocket::connected, this, &LineSocket::onConnected);
    connect(&m_sock, &QLocalSocket::readyRead, this, &LineSocket::onReadyRead);
    connect(&m_sock, &QLocalSocket::errorOccurred, this, &LineSocket::onError);
    connect(&m_sock, &QLocalSocket::disconnected, this, &LineSocket::onDisconnected);
    connect(&m_sock, &QLocalSocket::stateChanged, this, [this] { emit connectedChanged(); });
    m_connectTimeout.setSingleShot(true);
    m_connectTimeout.setInterval(3000);
    connect(&m_connectTimeout, &QTimer::timeout, this, [this] {
        if (m_sock.state() != QLocalSocket::ConnectedState) {
            m_sock.abort();
            failAll(QStringLiteral("timeout"));
        }
    });
}

LineSocket::~LineSocket()
{
    // Callbacks may not run during destruction: the engine may be gone.
    m_unsent.clear();
    m_inflight.clear();
    m_sock.abort();
}

void LineSocket::setPath(const QString &p)
{
    if (p == m_path)
        return;
    m_path = p;
    reset();
    emit pathChanged();
}

void LineSocket::setUseIds(bool v)
{
    if (v == m_useIds)
        return;
    m_useIds = v;
    emit useIdsChanged();
}

void LineSocket::setGreeting(const QVariantList &g)
{
    m_greeting = g;
    emit greetingChanged();
}

void LineSocket::setLastError(const QString &e)
{
    if (e == m_lastError)
        return;
    m_lastError = e;
    emit lastErrorChanged();
}

void LineSocket::reset()
{
    m_sock.abort();
    m_buf.clear();
    failAll(QStringLiteral("disconnected"));
}

void LineSocket::call(const QVariantMap &request, const QJSValue &callback)
{
    if (m_path.isEmpty()) {
        deliver(Pending{0, callback}, {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QStringLiteral("no socket")}, {QStringLiteral("unreachable"), true}});
        return;
    }
    if (m_sock.state() == QLocalSocket::ConnectedState) {
        writeLine(request, true, callback);
        return;
    }
    m_unsent.enqueue({request, callback});
    ensureConnected();
}

void LineSocket::ensureConnected()
{
    if (m_sock.state() != QLocalSocket::UnconnectedState)
        return;
    m_buf.clear();
    m_sock.connectToServer(m_path, QIODevice::ReadWrite);
    m_connectTimeout.start();
}

void LineSocket::onConnected()
{
    m_connectTimeout.stop();
    setLastError(QString());
    for (const QVariant &g : std::as_const(m_greeting))
        writeLine(g.toMap(), true, QJSValue());
    while (!m_unsent.isEmpty()) {
        auto [req, cb] = m_unsent.dequeue();
        writeLine(req, true, cb);
    }
}

void LineSocket::writeLine(QVariantMap request, bool track, const QJSValue &callback)
{
    Pending p{0, callback};
    if (m_useIds) {
        p.id = m_nextId++;
        request.insert(QStringLiteral("id"), p.id);
    }
    QByteArray line = QJsonDocument(QJsonObject::fromVariantMap(request)).toJson(QJsonDocument::Compact);
    line.append('\n');
    if (track)
        m_inflight.append(p);
    m_sock.write(line);
}

void LineSocket::onReadyRead()
{
    m_buf.append(m_sock.readAll());
    if (m_buf.size() > MaxLine) {
        m_sock.abort();
        failAll(QStringLiteral("reply too large"));
        return;
    }
    qsizetype nl;
    while ((nl = m_buf.indexOf('\n')) >= 0) {
        const QByteArray line = m_buf.left(nl);
        m_buf.remove(0, nl + 1);
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(line, &err);
        if (err.error != QJsonParseError::NoError || !doc.isObject())
            continue;
        const QVariantMap msg = doc.object().toVariantMap();
        if (m_useIds) {
            const qint64 id = msg.value(QStringLiteral("id")).toLongLong();
            bool matched = false;
            for (qsizetype i = 0; id != 0 && i < m_inflight.size(); ++i) {
                if (m_inflight[i].id == id) {
                    deliver(m_inflight.takeAt(i), msg);
                    matched = true;
                    break;
                }
            }
            if (!matched)
                emit message(msg);
        } else if (!m_inflight.isEmpty()) {
            deliver(m_inflight.takeFirst(), msg);
        } else {
            emit message(msg);
        }
    }
}

void LineSocket::onError(QLocalSocket::LocalSocketError)
{
    m_connectTimeout.stop();
    setLastError(m_sock.errorString());
    if (m_sock.state() != QLocalSocket::ConnectedState)
        failAll(m_sock.errorString());
}

void LineSocket::onDisconnected()
{
    failAll(QStringLiteral("disconnected"));
}

void LineSocket::failAll(const QString &error)
{
    // "unreachable" tells a failed connection from an error the service sent.
    const QVariantMap reply{{QStringLiteral("ok"), false}, {QStringLiteral("error"), error}, {QStringLiteral("unreachable"), true}};
    QList<Pending> pending = std::move(m_inflight);
    m_inflight.clear();
    while (!m_unsent.isEmpty())
        pending.append(Pending{0, m_unsent.dequeue().second});
    for (Pending &p : pending)
        deliver(p, reply);
}

void LineSocket::deliver(Pending p, const QVariantMap &reply)
{
    if (!p.callback.isCallable())
        return;
    QJSEngine *engine = qjsEngine(this);
    if (!engine)
        return;
    QJSValue r = p.callback.call({engine->toScriptValue(reply)});
    if (r.isError())
        qWarning("basalt-apps: reply callback failed: %s", qPrintable(r.toString()));
}
