// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Layouts
import Basalt.Ui

// A message box with a level color: results of checks, notes, errors.
Rectangle {
    id: b
    property string level: "info"
    property string title: ""
    property string text: ""
    property string iconName: level === "good" ? "check" : (level === "problem" ? "problem" : (level === "attention" ? "warning" : "info"))
    default property alias extra: more.data
    readonly property color tone: Theme.levelColor(level)

    implicitHeight: col.implicitHeight + 2 * Theme.s3
    radius: Theme.radiusMd
    color: Theme.alpha(tone, Theme.dark ? 0.14 : 0.08)
    border.width: 1
    border.color: Theme.alpha(tone, 0.5)
    Accessible.role: Accessible.AlertMessage
    Accessible.name: title !== "" ? title + ". " + text : text

    RowLayout {
        id: col
        anchors.fill: parent
        anchors.margins: Theme.s3
        spacing: Theme.s3
        Icon {
            name: b.iconName
            color: b.tone
            size: Theme.fontLarge * 1.5
            Layout.alignment: Qt.AlignTop
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.s1
            Txt {
                visible: b.title !== ""
                text: b.title
                font.weight: Font.DemiBold
                Layout.fillWidth: true
                Accessible.ignored: true
            }
            Txt {
                visible: b.text !== ""
                text: b.text
                Layout.fillWidth: true
                Accessible.ignored: true
            }
            ColumnLayout {
                id: more
                Layout.fillWidth: true
                spacing: Theme.s2
                visible: children.length > 0
            }
        }
    }
}
