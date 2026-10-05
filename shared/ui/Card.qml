// SPDX-License-Identifier: Apache-2.0
import QtQuick
import Basalt.Ui

// A card: surface color, border, rounded corners. With clickable set it
// is one focusable control (Enter or Space activates it, like a button)
// whose accessible name and description are given by the user of the card.
FocusScope {
    id: c
    default property alias content: inner.data
    property real padding: Theme.s4
    property color color: Theme.surfaceAlt
    property real radius: Theme.radiusLg
    property bool clickable: false
    property bool selected: false
    property string accessibleName: ""
    property string accessibleDescription: ""
    signal clicked()

    activeFocusOnTab: clickable
    implicitHeight: inner.childrenRect.height + 2 * padding

    Accessible.role: clickable ? Accessible.Button : Accessible.Grouping
    Accessible.name: accessibleName
    Accessible.description: accessibleDescription
    Accessible.focusable: clickable
    Accessible.onPressAction: if (clickable) c.clicked()

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: c.radius
        color: c.selected ? Theme.accentSoft : (ma.containsMouse && c.clickable ? Qt.tint(c.color, Theme.hover) : c.color)
        border.width: c.activeFocus ? 2 : 1
        border.color: c.activeFocus || c.selected ? Theme.focus : Theme.border
        Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.easing } }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: c.clickable
        hoverEnabled: c.clickable
        cursorShape: c.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: { c.forceActiveFocus(); c.clicked(); }
    }
    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: c.padding
    }
    Keys.onReturnPressed: if (clickable) c.clicked()
    Keys.onEnterPressed: if (clickable) c.clicked()
    Keys.onSpacePressed: if (clickable) c.clicked()
}
