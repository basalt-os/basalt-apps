// SPDX-License-Identifier: Apache-2.0
pragma Singleton

import QtQuick
import Basalt.Ui

// Changes an app wants go through the Basalt shell: the app proposes a
// typed action, the shell shows its confirmation sheet, the person decides
// and the shell writes it to its activity log. Apps never change system
// state themselves, and the shell lets only its own UI confirm.
QtObject {
    id: a

    // Names of the typed actions the running shell offers.
    property var names: []
    readonly property bool available: names.length > 0

    function has(name) { return names.indexOf(name) >= 0; }

    function load() {
        Theme.shell.call({ op: "actions" }, function (r) {
            if (r.ok && r.result) {
                const out = [];
                for (let i = 0; i < r.result.length; i++)
                    out.push(r.result[i].name);
                a.names = out;
            } else {
                a.names = [];
            }
        });
    }

    // Propose calls ([{action, args}]) with a sentence saying why; cb gets
    // the proposal ({id, status}) or an error. Then wait() follows it.
    function propose(calls, request, cb) {
        Theme.shell.call({ op: "propose", args: { calls: calls, request: request, wait: 0 } }, function (r) {
            cb(r.ok ? { ok: true, proposal: r.result } : { ok: false, error: r.error || "unavailable" });
        });
    }

    // Wait for the person's decision (up to `seconds`); cb gets the proposal.
    function wait(id, seconds, cb) {
        Theme.shell.call({ op: "wait", args: { id: id, wait: seconds } }, function (r) {
            cb(r.ok ? { ok: true, proposal: r.result } : { ok: false, error: r.error || "unavailable" });
        });
    }

    property Timer reload: Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: a.load()
    }
}
