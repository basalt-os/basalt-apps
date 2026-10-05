// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Layouts
import Basalt.Ui

// One record in the timeline: who (icon), what (the sentence), when, and
// the result when it was refused or failed.
Rectangle {
    id: row
    property var record: ({})
    property bool selected: false
    property bool current: false
    signal activated()

    readonly property string whoKind: record.producer ? Words.who(record) : "system"
    readonly property string sentence: record.producer ? Words.sentence(record) : ""
    readonly property bool notable: record.outcome === "denied" || record.outcome === "error"

    implicitHeight: lay.implicitHeight + Theme.s3 * 2
    radius: Theme.radiusMd
    color: selected ? Theme.accentSoft : (ma.containsMouse ? Theme.hover : "transparent")
    border.width: current && ListView.view && ListView.view.activeFocus ? 2 : 0
    border.color: Theme.focus

    Accessible.role: Accessible.ListItem
    Accessible.name: sentence
    //: Read after a record's sentence: when, who, result.
    Accessible.description: qsTr("%1, %2, %3").arg(Fmt.dateTime(record.time)).arg(Words.actor(record)).arg(Words.outcomeLabel(record.outcome))
    Accessible.selected: selected
    Accessible.onPressAction: row.activated()

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.activated()
    }

    RowLayout {
        id: lay
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Theme.s3
        anchors.rightMargin: Theme.s3
        spacing: Theme.s3

        Rectangle {
            Layout.alignment: Qt.AlignTop
            implicitWidth: Theme.fontSize * 3
            implicitHeight: implicitWidth
            radius: width / 2
            color: row.notable ? Theme.alpha(Theme.warning, 0.16) : Theme.surface
            border.width: 1
            border.color: Theme.border
            Icon {
                anchors.centerIn: parent
                name: Words.whoIcon(row.whoKind)
                size: Theme.fontSize * 1.6
                color: row.notable ? Theme.warning : Theme.textMuted
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.s1
            Txt {
                text: row.sentence
                maximumLineCount: 2
                elide: Text.ElideRight
                Layout.fillWidth: true
                Accessible.ignored: true
            }
            Flow {
                Layout.fillWidth: true
                spacing: Theme.s2
                Txt {
                    text: Fmt.time(row.record.time)
                    role: "small"
                    muted: true
                    wrapMode: Text.NoWrap
                    Accessible.ignored: true
                }
                Txt {
                    text: Words.actor(row.record)
                    role: "small"
                    muted: true
                    wrapMode: Text.NoWrap
                    Accessible.ignored: true
                }
                StatusBadge {
                    visible: row.notable
                    level: Words.outcomeLevel(row.record.outcome)
                    label: Words.outcomeLabel(row.record.outcome)
                    Accessible.ignored: true
                }
                StatusBadge {
                    visible: row.record.severity === "warning" || row.record.severity === "critical"
                    level: Words.severityLevel(row.record.severity)
                    label: Words.severityLabel(row.record.severity)
                    Accessible.ignored: true
                }
            }
        }
    }
}
