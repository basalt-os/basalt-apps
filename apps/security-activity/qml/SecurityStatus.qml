// SPDX-License-Identifier: Apache-2.0
pragma Singleton

import QtQuick
import Basalt.Ui

// The security state from basalt-security-status (a read-only system
// service; the app cannot read the LUKS header or the snapshot list
// itself, and needs no privilege for this).
QtObject {
    id: s

    readonly property string socketPath: "/run/basalt-security-status/status.sock"
    property var doc: null
    property bool admin: false
    property bool loading: false
    property string error: ""
    property string loadedAt: ""

    readonly property var items: Items.build(s.doc, Ledger.status, Ledger.verify)
    readonly property int attentionCount: {
        let n = 0;
        for (let i = 0; i < items.length; i++)
            if (items[i].level === "attention" || items[i].level === "problem")
                n++;
        return n;
    }
    // Warnings the owner accepted: shown in their own state, not counted.
    readonly property int acceptedCount: {
        let n = 0;
        for (let i = 0; i < items.length; i++)
            if (items[i].level === "accepted")
                n++;
        return n;
    }
    readonly property bool anyProblem: {
        for (let i = 0; i < items.length; i++)
            if (items[i].level === "problem")
                return true;
        return false;
    }

    function load(force) {
        s.loading = true;
        sock.call({ op: force ? "refresh" : "status" }, function (r) {
            s.loading = false;
            if (r.ok && r.status) {
                s.doc = r.status;
                s.admin = r.admin === true;
                s.error = "";
                s.loadedAt = new Date().toISOString();
            } else {
                s.error = r.error || "unavailable";
            }
        });
        ShellActions.load();
    }

    property LineSocket sock: LineSocket { path: s.socketPath }

    property Timer poll: Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: s.load(false)
    }
}
