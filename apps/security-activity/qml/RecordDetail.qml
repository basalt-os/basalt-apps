// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Layouts
import Basalt.Ui

// Everything about one record: the sentence, who, what, when, the
// result, the session it belongs to, and the raw fields for experts.
ColumnLayout {
    id: d
    property var record: null
    property bool showTechnical: false
    signal showSession(string session)
    spacing: Theme.s4

    readonly property var r: record || ({})
    readonly property var subj: r.subject || ({})
    readonly property string whoKind: r.producer ? Words.who(r) : "system"

    // "Agent claude", "Administrator: basalt", "System".
    function whoText() {
        const label = Words.whoLabel(d.whoKind);
        const actor = Words.actor(d.r);
        if (d.whoKind === "agent" || actor === label)
            return actor;
        return qsTr("%1: %2").arg(label).arg(actor);
    }

    function dataLines() {
        const out = [];
        const dd = r.data || {};
        for (const k in dd) {
            const v = dd[k];
            out.push({ label: k, value: (typeof v === "object") ? JSON.stringify(v) : "" + v });
        }
        return out;
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.s2
        StatusBadge {
            level: Words.outcomeLevel(d.r.outcome)
            label: Words.outcomeLabel(d.r.outcome)
        }
        StatusBadge {
            level: Words.severityLevel(d.r.severity)
            label: Words.severityLabel(d.r.severity)
        }
        Item { Layout.fillWidth: true }
    }
    Txt {
        text: d.r.producer ? Words.sentence(d.r) : ""
        role: "large"
        Layout.fillWidth: true
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.s2
        FactRow { label: qsTr("When"); value: qsTr("%1 (%2)").arg(Fmt.dateTime(d.r.time)).arg(Fmt.ago(d.r.time)) }
        //: Who did it: agent, assistant, administrator or system, then a name.
        FactRow { label: qsTr("Who"); value: d.whoText() }
        FactRow { label: qsTr("Result"); value: Words.outcomeLabel(d.r.outcome) }
        FactRow { label: qsTr("Importance"); value: Words.severityLabel(d.r.severity) }
        FactRow { visible: !!d.r.session; label: qsTr("Agent session"); value: d.r.session || ""; mono: true }
        FactRow { visible: !!d.subj.profile; label: qsTr("Agent profile"); value: d.subj.profile || "" }
        FactRow { visible: !!d.subj.mode; label: qsTr("Mode"); value: Words.modeLabel(d.subj.mode) }
        FactRow { visible: !!d.subj.project; label: qsTr("Project"); value: Words.shortPath(d.subj.project) ; mono: true }
        FactRow { visible: !!d.subj.app; label: qsTr("App"); value: d.subj.app || "" }
        //: The ledger's sequence number of a record.
        FactRow { label: qsTr("Record"); value: "#" + Fmt.num(d.r.seq); mono: true }
    }

    Flow {
        Layout.fillWidth: true
        spacing: Theme.s2
        Btn {
            visible: !!d.r.session && Ledger.session !== d.r.session
            text: qsTr("Show this session only")
            iconName: "filter"
            variant: "outline"
            onClicked: d.showSession(d.r.session)
        }
        Btn {
            text: qsTr("Copy record number")
            iconName: "copy"
            variant: "outline"
            onClicked: AppInfo.copyText("" + d.r.seq)
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.s2
        Btn {
            text: d.showTechnical ? qsTr("Hide technical details") : qsTr("Show technical details")
            iconName: d.showTechnical ? "chevron-down" : "chevron"
            onClicked: d.showTechnical = !d.showTechnical
        }
        ColumnLayout {
            visible: d.showTechnical
            Layout.fillWidth: true
            spacing: Theme.s2
            FactRow { visible: AppInfo.translated; label: qsTr("Ledger text (English)"); value: d.r.text || "" }
            FactRow { label: qsTr("Event"); value: d.r.event || ""; mono: true }
            FactRow { label: qsTr("Program"); value: d.r.producer || ""; mono: true }
            FactRow { label: qsTr("Happened"); value: d.r.time || ""; mono: true }
            FactRow { label: qsTr("Recorded"); value: d.r.received || ""; mono: true }
            FactRow { visible: !!d.subj.level; label: qsTr("SELinux level"); value: d.subj.level || ""; mono: true }
            FactRow { visible: !!(d.r.peer && d.r.peer.context); label: qsTr("Sent by"); value: d.r.peer ? (d.r.peer.context || "") : ""; mono: true }
            FactRow { label: qsTr("Hash"); value: d.r.hash || ""; mono: true }
            FactRow { label: qsTr("Previous hash"); value: d.r.prev || ""; mono: true }
            Repeater {
                model: d.showTechnical ? d.dataLines() : []
                FactRow {
                    required property var modelData
                    label: modelData.label
                    value: modelData.value
                    mono: true
                    Layout.fillWidth: true
                }
            }
        }
    }
}
