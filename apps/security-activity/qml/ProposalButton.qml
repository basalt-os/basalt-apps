// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Layouts
import Basalt.Ui

// A "what to do" action. The app does not act itself:
//
// - kind "ask" (the default): the shell's command bar opens with the
//   question and runs it (`text`, and `system`: the exact assistant
//   request). A change the assistant prepares there (an audit run, an
//   accepted risk) waits for the person's Apply and the approval gate;
//   nothing needs confirming to open the bar.
// - kind "propose": a typed action of the shell (calls), which shows its
//   confirmation sheet; this button follows the person's decision.
ColumnLayout {
    id: p
    property var action: ({})
    // compact: on a card, the button only (the outcome shows in the card).
    property bool compact: false
    property string phase: ""   // "", waiting, opened, applied, declined, expired, failed, error
    property string error: ""
    readonly property bool asks: (p.action.kind || "ask") === "ask"
    spacing: Theme.s1
    Layout.fillWidth: true

    function follow(proposal) {
        ShellActions.wait(proposal.id, 120, function (w) {
            if (!w.ok) {
                p.phase = "error";
                p.error = w.error;
                return;
            }
            p.phase = w.proposal.status === "pending" ? "expired" : w.proposal.status;
        });
    }

    function run() {
        p.phase = "waiting";
        p.error = "";
        if (p.asks) {
            ShellActions.ask(p.action.text, p.action.system || [], function (r) {
                if (!r.ok) {
                    p.phase = "error";
                    p.error = r.error;
                } else if (r.proposal) {
                    p.follow(r.proposal);   // an older shell: through its confirmation
                } else {
                    p.phase = "opened";
                }
            });
            return;
        }
        ShellActions.propose(p.action.calls, p.action.request, function (r) {
            if (!r.ok) {
                p.phase = "error";
                p.error = r.error;
                return;
            }
            p.follow(r.proposal);
        });
    }

    Btn {
        text: p.action.label || ""
        iconName: p.action.icon || ""
        variant: p.action.primary ? "primary" : "outline"
        enabled: p.phase !== "waiting"
        Accessible.description: p.action.hint || ""
        Layout.alignment: Qt.AlignLeft
        // No Layout.maximumWidth bound to p.width: a layout takes its
        // maximum from its children, so that binding locked p (and the
        // button) at 0 px wide; the label still drew, but no click or key
        // reached it (0.2.0, every action of the app). A long label
        // shrinks and elides through the button's minimum width (0).
        onClicked: p.run()
    }
    Txt {
        visible: !p.compact && (p.action.hint || "") !== "" && p.phase === ""
        text: p.action.hint || ""
        muted: true
        role: "small"
        Layout.fillWidth: true
    }
    Txt {
        visible: p.phase !== "" && !(p.compact && p.phase === "waiting")
        Layout.fillWidth: true
        role: "small"
        color: p.phase === "applied" || p.phase === "opened" ? Theme.success : (p.phase === "waiting" ? Theme.textMuted : Theme.warning)
        text: {
            switch (p.phase) {
            //: After asking the shell: the shell now shows its confirmation sheet.
            case "waiting": return p.asks ? qsTr("Opening the command bar.") : qsTr("Waiting for your confirmation in the shell.");
            //: The command bar opened with the question; its answer, and any change to approve, are there.
            case "opened": return qsTr("Asked in the command bar. The answer, and any change to approve, are there.");
            case "applied": return qsTr("Done.");
            case "declined": return qsTr("You declined it in the shell. Nothing changed.");
            case "expired": return qsTr("The request expired without an answer. Nothing changed.");
            case "failed": return qsTr("The shell could not carry it out.");
            case "error": return p.error !== "" && p.error !== "unavailable"
                                 //: %1 is the shell's reason, in English (for example "the screen is locked").
                                 ? qsTr("The shell said no: %1").arg(p.error)
                                 : qsTr("The shell did not answer; is the Basalt shell running?");
            default: return "";
            }
        }
        Accessible.role: Accessible.StaticText
    }
    // The outcome fades back to the button after a while.
    Timer {
        interval: 12000
        running: p.phase === "opened" || p.phase === "applied"
        onTriggered: p.phase = ""
    }
}
