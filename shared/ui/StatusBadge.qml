// SPDX-License-Identifier: Apache-2.0
import QtQuick
import Basalt.Ui

// A status pill: icon and word for a level (good, info, attention,
// problem, accepted, unknown). Color is never the only signal: the word and the
// icon say the same.
Rectangle {
    id: b
    property string level: "unknown"
    property string label: defaultLabel(level)
    readonly property color tone: Theme.levelColor(level)

    function defaultLabel(l) {
        switch (l) {
        //: Status of a security item: all is well.
        case "good": return qsTr("Good");
        //: Status of a security item: informational, nothing to do.
        case "info": return qsTr("Note");
        //: Status of a security item: the person should look at it.
        case "attention": return qsTr("Needs attention");
        //: Status of a security item: something is wrong.
        case "problem": return qsTr("Problem");
        //: Status of a security item: a warning the owner knowingly accepted.
        case "accepted": return qsTr("Risk accepted");
        //: Status of a security item: the app could not tell.
        default: return qsTr("Unknown");
        }
    }

    function iconFor(l) {
        switch (l) {
        case "good": return "check";
        case "attention": return "warning";
        case "problem": return "problem";
        case "info": return "info";
        case "accepted": return "accepted";
        default: return "unknown";
        }
    }

    implicitHeight: row.implicitHeight + Theme.s1 * 1.5
    implicitWidth: row.implicitWidth + Theme.s3
    radius: height / 2
    color: Theme.alpha(tone, Theme.dark ? 0.18 : 0.12)
    border.width: 1
    border.color: Theme.alpha(tone, 0.45)

    Accessible.role: Accessible.StaticText
    Accessible.name: label

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.s1
        Icon {
            name: b.iconFor(b.level)
            size: Theme.fontSmall * 1.5
            color: b.tone
            stroke: 2.2
            anchors.verticalCenter: parent.verticalCenter
        }
        Txt {
            text: b.label
            role: "label"
            color: b.tone
            wrapMode: Text.NoWrap
            anchors.verticalCenter: parent.verticalCenter
            Accessible.ignored: true
        }
    }
}
