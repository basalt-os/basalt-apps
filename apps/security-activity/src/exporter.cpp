// SPDX-License-Identifier: Apache-2.0
#include "exporter.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJSEngine>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlEngine>
#include <QTimer>

namespace {
const QString LedgerCli = QStringLiteral("/usr/bin/basalt-ledger");
const QString HostKey = QStringLiteral("/var/log/basalt-ledger/keys/export.pub");
constexpr int TimeoutMs = 60000;

QString ledgerCli()
{
    // Tests and development builds may point at another binary.
    const QString env = qEnvironmentVariable("BASALT_LEDGER_CLI");
    return env.isEmpty() ? LedgerCli : env;
}
} // namespace

Exporter::Exporter(QObject *parent)
    : QObject(parent)
{
}

QString Exporter::directory() const
{
    return QDir::homePath() + QStringLiteral("/basalt-exports");
}

void Exporter::setBusy(bool b)
{
    if (b == m_busy)
        return;
    m_busy = b;
    emit busyChanged();
}

void Exporter::finish(const QJSValue &callback, const QVariantMap &result)
{
    setBusy(false);
    if (!callback.isCallable())
        return;
    if (QJSEngine *engine = qjsEngine(this)) {
        QJSValue cb = callback;
        cb.call({engine->toScriptValue(result)});
    }
}

void Exporter::exportRecords(const QVariantMap &filter, const QJSValue &callback)
{
    if (m_busy) {
        finish(callback, {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QStringLiteral("busy")}});
        return;
    }
    setBusy(true);
    QDir dir(directory());
    if (!dir.exists() && !QDir().mkpath(dir.path())) {
        finish(callback, {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QStringLiteral("cannot create %1").arg(dir.path())}});
        return;
    }
    QFile::setPermissions(dir.path(), QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    const QString stamp = QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss"));
    QString path = dir.filePath(QStringLiteral("ledger-%1.json").arg(stamp));
    for (int i = 2; QFileInfo::exists(path); ++i)
        path = dir.filePath(QStringLiteral("ledger-%1-%2.json").arg(stamp).arg(i));

    QStringList args{QStringLiteral("export")};
    static const QStringList keys{QStringLiteral("since"), QStringLiteral("until"), QStringLiteral("severity"),
                                  QStringLiteral("session"), QStringLiteral("agent"), QStringLiteral("project"),
                                  QStringLiteral("app"), QStringLiteral("outcome"), QStringLiteral("producer")};
    for (const QString &k : keys) {
        const QString v = filter.value(k).toString();
        // Values are single arguments; a value that looks like an option
        // is refused rather than passed on.
        if (v.isEmpty())
            continue;
        if (v.startsWith(QLatin1Char('-'))) {
            finish(callback, {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QStringLiteral("bad filter value")}});
            return;
        }
        args << QStringLiteral("--") + k << v;
    }
    args << QStringLiteral("-o") << path;

    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    connect(p, &QProcess::finished, this, [this, p, path, callback](int code, QProcess::ExitStatus st) {
        const QString out = QString::fromUtf8(p->readAll()).trimmed();
        p->deleteLater();
        if (st != QProcess::NormalExit || code != 0 || !QFileInfo::exists(path)) {
            finish(callback, {{QStringLiteral("ok"), false}, {QStringLiteral("error"), out.isEmpty() ? QStringLiteral("export failed") : out}});
            return;
        }
        QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        QVariantMap result = readExport(path);
        result.insert(QStringLiteral("ok"), true);
        result.insert(QStringLiteral("path"), path);
        result.insert(QStringLiteral("exportOutput"), out);
        runVerify(path, result, callback);
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, callback](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        p->deleteLater();
        finish(callback, {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QStringLiteral("basalt-ledger is not installed")}});
    });
    p->start(ledgerCli(), args);
    QTimer::singleShot(TimeoutMs, p, [p] { p->kill(); });
}

void Exporter::verifyFile(const QString &path, const QJSValue &callback)
{
    if (m_busy) {
        finish(callback, {{QStringLiteral("ok"), false}, {QStringLiteral("error"), QStringLiteral("busy")}});
        return;
    }
    setBusy(true);
    QVariantMap result = readExport(path);
    result.insert(QStringLiteral("ok"), true);
    result.insert(QStringLiteral("path"), path);
    runVerify(path, result, callback);
}

void Exporter::runVerify(const QString &path, QVariantMap result, const QJSValue &callback)
{
    QStringList args{QStringLiteral("verify-export"), path};
    if (QFileInfo::exists(HostKey))
        args << QStringLiteral("--key") << HostKey;
    result.insert(QStringLiteral("checkedAgainstHostKey"), QFileInfo::exists(HostKey));
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    connect(p, &QProcess::finished, this, [this, p, result, callback](int code, QProcess::ExitStatus st) mutable {
        result.insert(QStringLiteral("verified"), st == QProcess::NormalExit && code == 0);
        result.insert(QStringLiteral("verifyOutput"), QString::fromUtf8(p->readAll()).trimmed());
        p->deleteLater();
        finish(callback, result);
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, result, callback](QProcess::ProcessError e) mutable {
        if (e != QProcess::FailedToStart)
            return;
        p->deleteLater();
        result.insert(QStringLiteral("verified"), false);
        result.insert(QStringLiteral("verifyOutput"), QStringLiteral("basalt-ledger is not installed"));
        finish(callback, result);
    });
    p->start(ledgerCli(), args);
    QTimer::singleShot(TimeoutMs, p, [p] { p->kill(); });
}

QVariantMap Exporter::readExport(const QString &path)
{
    // For display only; the signature check is verify-export's.
    QVariantMap m;
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly) || f.size() > 512 * 1024 * 1024)
        return m;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    const QJsonObject chain = o.value(QStringLiteral("chain")).toObject();
    m.insert(QStringLiteral("records"), o.value(QStringLiteral("records")).toArray().size());
    m.insert(QStringLiteral("firstSeq"), chain.value(QStringLiteral("first_seq")).toVariant());
    m.insert(QStringLiteral("lastSeq"), chain.value(QStringLiteral("last_seq")).toVariant());
    m.insert(QStringLiteral("chainVerified"), chain.value(QStringLiteral("verified")).toBool());
    m.insert(QStringLiteral("keyKind"), o.value(QStringLiteral("key_kind")).toString());
    m.insert(QStringLiteral("keyId"), o.value(QStringLiteral("key_id")).toString());
    m.insert(QStringLiteral("host"), o.value(QStringLiteral("host")).toString());
    m.insert(QStringLiteral("generated"), o.value(QStringLiteral("generated")).toString());
    return m;
}
