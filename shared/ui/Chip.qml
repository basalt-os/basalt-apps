// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Controls.Basic as C
import Basalt.Ui

// A filter chip: a button with a rounded outline that shows whether its
// filter is on (selected). The page owns the state: a click asks to change
// it, the chip only shows it.
C.Button {
    id: c
    property string iconName: ""
    property bool selected: false
    checkable: false
    focusPolicy: Qt.StrongFocus
    hoverEnabled: true
    leftPadding: Theme.s3
    rightPadding: Theme.s3
    topPadding: Theme.s1 * 1.5
    bottomPadding: Theme.s1 * 1.5
    Accessible.role: Accessible.CheckBox
    Accessible.name: text
    Accessible.checkable: true
    Accessible.checked: selected

    contentItem: Row {
        spacing: Theme.s1 * 1.5
        Icon {
            visible: c.iconName !== ""
            name: c.iconName
            size: Theme.fontSize * 1.3
            color: c.selected ? Theme.accent : Theme.textMuted
            anchors.verticalCenter: parent.verticalCenter
        }
        Txt {
            text: c.text
            wrapMode: Text.NoWrap
            color: c.selected ? Theme.accent : Theme.text
            font.weight: c.selected ? Font.DemiBold : Font.Normal
            anchors.verticalCenter: parent.verticalCenter
            Accessible.ignored: true
        }
    }
    // Enter activates, like Space.
    Keys.onReturnPressed: c.clicked()
    Keys.onEnterPressed: c.clicked()

    background: Rectangle {
        radius: height / 2
        color: c.selected ? Theme.accentSoft : (c.hovered ? Theme.hover : "transparent")
        border.width: c.visualFocus ? 2 : 1
        border.color: c.visualFocus || c.selected ? Theme.focus : Theme.border
        Behavior on color { ColorAnimation { duration: Theme.fast } }
    }
}
