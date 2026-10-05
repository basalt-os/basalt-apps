// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Layouts
import Basalt.Ui

// A "what to do" action. The app does not act: it proposes the typed
// action to the shell, the shell shows its confirmation sheet, and this
// button follows the person's decision.
ColumnLayout {
    id: p
    property var action: ({})
    property string phase: ""   // "", waiting, applied, declined, expired, failed, error
    property string error: ""
    spacing: Theme.s1
    Layout.fillWidth: true

    Btn {
        text: p.action.label || ""
        iconName: p.action.icon || ""
        variant: "outline"
        enabled: p.phase !== "waiting"
        Layout.alignment: Qt.AlignLeft
        onClicked: {
            p.phase = "waiting";
            p.error = "";
            ShellActions.propose(p.action.calls, p.action.request, function (r) {
                if (!r.ok) {
                    p.phase = "error";
                    p.error = r.error;
                    return;
                }
                ShellActions.wait(r.proposal.id, 120, function (w) {
                    if (!w.ok) {
                        p.phase = "error";
                        p.error = w.error;
                        return;
                    }
                    p.phase = w.proposal.status === "pending" ? "expired" : w.proposal.status;
                });
            });
        }
    }
    Txt {
        visible: p.action.hint && p.phase !== "error"
        text: p.action.hint || ""
        muted: true
        role: "small"
        Layout.fillWidth: true
    }
    Txt {
        visible: p.phase !== ""
        Layout.fillWidth: true
        role: "small"
        color: p.phase === "applied" ? Theme.success : (p.phase === "waiting" ? Theme.textMuted : Theme.warning)
        text: {
            switch (p.phase) {
            //: After asking the shell: the shell now shows its confirmation sheet.
            case "waiting": return qsTr("Waiting for your confirmation in the shell.");
            case "applied": return qsTr("Done.");
            case "declined": return qsTr("You declined it in the shell. Nothing changed.");
            case "expired": return qsTr("The request expired without an answer. Nothing changed.");
            case "failed": return qsTr("The shell could not carry it out.");
            case "error": return qsTr("The shell did not answer; is the Basalt shell running?");
            default: return "";
            }
        }
        Accessible.role: Accessible.StaticText
    }
}
