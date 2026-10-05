// SPDX-License-Identifier: Apache-2.0
pragma Singleton

import QtQuick
import Basalt.Ui

// The activity record: basalt-ledger's JSON API on its socket. The ledger
// answers each person with the records of their own account (root sees
// all); the app only reads (query, status, verify). Signed exports go
// through the basalt-ledger command (see Exporter), so the file is written
// exactly as the ledger signed it.
QtObject {
    id: l

    readonly property string socketPath: "/run/basalt-ledger/ledger.sock"

    // Server-side filter: period and minimum severity.
    property string period: "7d"     // today, 7d, 30d, all
    property string minSeverity: ""  // "", notice, warning, critical
    property string session: ""      // one agent session

    // Records, newest first.
    property var records: []
    property bool loading: false
    property bool reachable: true
    property string error: ""
    property var status: null        // op "status"
    property var verify: null        // last check: { ok, at, summary, error }
    property bool verifying: false
    readonly property int limit: 1000
    property int lastSeq: 0

    signal changed()

    function sinceFor(p) {
        const d = new Date();
        switch (p) {
        case "today":
            d.setHours(0, 0, 0, 0);
            return d.toISOString();
        case "7d":
            d.setDate(d.getDate() - 7);
            return d.toISOString();
        case "30d":
            d.setDate(d.getDate() - 30);
            return d.toISOString();
        default:
            return "";
        }
    }

    function filter() {
        const f = { limit: l.limit };
        const since = sinceFor(l.period);
        if (since !== "")
            f.since = since;
        if (l.minSeverity !== "")
            f.severity = l.minSeverity;
        if (l.session !== "")
            f.session = l.session;
        return f;
    }

    function load() {
        l.loading = true;
        const f = filter();
        sock.call({ op: "query", filter: f }, function (r) {
            l.loading = false;
            l.reachable = r.unreachable !== true;
            if (!r.ok) {
                l.error = r.error || "";
                l.records = [];
                l.changed();
                return;
            }
            l.error = "";
            const recs = r.records || [];
            recs.reverse();
            l.records = recs;
            l.lastSeq = recs.length ? recs[0].seq : l.lastSeq;
            l.changed();
        });
        loadStatus();
    }

    // New records since the newest one shown.
    function poll() {
        if (l.loading)
            return;
        if (!l.reachable) {
            load();
            return;
        }
        const f = filter();
        f.after_seq = l.lastSeq;
        f.limit = 200;
        sock.call({ op: "query", filter: f }, function (r) {
            if (!r.ok || !r.records || r.records.length === 0)
                return;
            const fresh = r.records.slice().reverse();
            l.records = fresh.concat(l.records).slice(0, l.limit);
            l.lastSeq = l.records[0].seq;
            l.changed();
        });
    }

    function loadStatus() {
        sock.call({ op: "status" }, function (r) {
            l.status = r.ok ? r.status : null;
        });
    }

    function runVerify() {
        l.verifying = true;
        sock.call({ op: "verify" }, function (r) {
            l.verifying = false;
            l.verify = { ok: r.ok === true, at: new Date().toISOString(), summary: r.verify || null, error: r.ok ? "" : (r.error || "") };
        });
    }

    property LineSocket sock: LineSocket { path: l.socketPath }

    property Timer pollTimer: Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: l.poll()
    }

    onPeriodChanged: load()
    onMinSeverityChanged: load()
    onSessionChanged: load()
}
