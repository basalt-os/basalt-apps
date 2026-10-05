// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Controls.Basic as C
import Basalt.Ui

// A single-line text field with a search icon and a clear button.
C.TextField {
    id: f
    property string iconName: "search"
    color: Theme.text
    placeholderTextColor: Theme.textMuted
    selectionColor: Theme.accent
    selectedTextColor: Theme.accentText
    font.family: Theme.fontFamily
    font.pointSize: Theme.fontSize
    leftPadding: Theme.s3 + Theme.fontSize * 1.5 + Theme.s2
    rightPadding: clear.visible ? clear.width + Theme.s2 : Theme.s3
    topPadding: Theme.s2 * 1.25
    bottomPadding: Theme.s2 * 1.25
    Accessible.role: Accessible.EditableText
    Accessible.name: placeholderText
    Keys.onEscapePressed: event => {
        if (text !== "") { text = ""; event.accepted = true; } else { event.accepted = false; }
    }

    background: Rectangle {
        radius: Theme.radiusMd
        color: Theme.bg
        border.width: f.activeFocus ? 2 : 1
        border.color: f.activeFocus ? Theme.focus : Theme.border
        Icon {
            name: f.iconName
            size: Theme.fontSize * 1.5
            color: Theme.textMuted
            anchors.left: parent.left
            anchors.leftMargin: Theme.s3
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    Btn {
        id: clear
        visible: f.text !== ""
        iconName: "close"
        iconSize: Theme.fontSize * 1.2
        //: Button that empties the search field.
        accessibleName: qsTr("Clear search")
        anchors.right: parent.right
        anchors.rightMargin: Theme.s1
        anchors.verticalCenter: parent.verticalCenter
        onClicked: { f.text = ""; f.forceActiveFocus(); }
    }
}
