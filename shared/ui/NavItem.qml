// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Controls.Basic as C
import Basalt.Ui

// A navigation entry (side rail on wide windows, segmented tabs on narrow
// ones): icon, label, optional count, selected state.
C.TabButton {
    id: n
    property string iconName: ""
    property int count: 0
    property bool compact: false
    // The page shown; the window owns it (a click asks to change it).
    property bool selected: false
    checkable: false
    focusPolicy: Qt.StrongFocus
    hoverEnabled: true
    padding: Theme.s2
    leftPadding: compact ? Theme.s2 : Theme.s3
    rightPadding: Theme.s3
    Accessible.role: Accessible.PageTab
    Accessible.name: text
    Accessible.selected: selected

    contentItem: Row {
        spacing: Theme.s2
        Icon {
            name: n.iconName
            size: Theme.fontSize * 1.6
            color: n.selected ? Theme.accent : Theme.textMuted
            anchors.verticalCenter: parent.verticalCenter
        }
        Txt {
            text: n.text
            wrapMode: Text.NoWrap
            color: n.selected ? Theme.text : Theme.textMuted
            font.weight: n.selected ? Font.DemiBold : Font.Medium
            anchors.verticalCenter: parent.verticalCenter
            Accessible.ignored: true
        }
        Rectangle {
            visible: n.count > 0
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(height, cnt.implicitWidth + Theme.s2)
            height: cnt.implicitHeight + 2
            radius: height / 2
            color: Theme.warning
            Txt {
                id: cnt
                anchors.centerIn: parent
                text: Number(n.count).toLocaleString(Qt.locale(), "f", 0)
                role: "small"
                color: "#ffffff"
                font.weight: Font.DemiBold
                wrapMode: Text.NoWrap
                Accessible.ignored: true
            }
        }
    }
    // Enter selects, like Space (TabButton handles only Space).
    Keys.onReturnPressed: n.clicked()
    Keys.onEnterPressed: n.clicked()

    background: Rectangle {
        radius: Theme.radiusMd
        color: n.selected ? Theme.accentSoft : (n.hovered ? Theme.hover : "transparent")
        border.width: n.visualFocus ? 2 : 0
        border.color: Theme.focus
    }
}
