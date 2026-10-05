// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import Basalt.Ui

// A modal sheet: a centered panel on wide windows, the whole window on
// narrow ones (phones, a narrow tiled window). Escape or the close button
// closes it and focus returns to where it was. The content scrolls.
C.Popup {
    id: s
    property string title: ""
    default property alias content: body.data
    // Buttons at the bottom (a Row or RowLayout of Btn).
    property alias footer: foot.data
    readonly property bool full: parent ? parent.width < 720 : false
    property real maxWidth: 640
    property Item returnFocus: null

    parent: C.Overlay.overlay
    modal: true
    focus: true
    closePolicy: C.Popup.CloseOnEscape | C.Popup.CloseOnPressOutside
    padding: 0
    width: full ? parent.width : Math.min(maxWidth, parent.width - 2 * Theme.s8)
    height: full ? parent.height : Math.min(implicitHeight, parent.height - 2 * Theme.s8)
    x: full ? 0 : Math.round((parent.width - width) / 2)
    y: full ? 0 : Math.round((parent.height - height) / 2)
    implicitHeight: header.implicitHeight + flick.contentHeight + (foot.children.length > 0 ? foot.implicitHeight + Theme.s4 * 2 : 0) + Theme.s4

    onOpened: { returnFocus = returnFocus || null; closeBtn.forceActiveFocus(); }
    onClosed: if (returnFocus) returnFocus.forceActiveFocus()

    C.Overlay.modal: Rectangle { color: Theme.scrim }

    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.fast } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.fast } }

    background: Rectangle {
        color: Theme.surfaceAlt
        radius: s.full ? 0 : Theme.radiusLg
        border.width: s.full ? 0 : 1
        border.color: Theme.border
    }

    contentItem: ColumnLayout {
        spacing: 0
        Accessible.role: Accessible.Dialog
        Accessible.name: s.title
        RowLayout {
            id: header
            Layout.fillWidth: true
            Layout.margins: Theme.s4
            Layout.bottomMargin: Theme.s2
            spacing: Theme.s2
            Txt {
                text: s.title
                role: "title"
                Layout.fillWidth: true
                Accessible.role: Accessible.Heading
            }
            Btn {
                id: closeBtn
                iconName: "close"
                //: Closes a dialog or detail panel.
                accessibleName: qsTr("Close")
                Layout.alignment: Qt.AlignTop
                onClicked: s.close()
            }
        }
        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: contentHeight
            clip: true
            contentWidth: width
            contentHeight: body.childrenRect.height + Theme.s2
            boundsBehavior: Flickable.StopAtBounds
            C.ScrollBar.vertical: C.ScrollBar { policy: flick.contentHeight > flick.height ? C.ScrollBar.AsNeeded : C.ScrollBar.AlwaysOff }
            Item {
                id: body
                x: Theme.s4
                width: flick.width - 2 * Theme.s4
                height: childrenRect.height
            }
        }
        Item {
            id: foot
            visible: children.length > 0
            Layout.fillWidth: true
            Layout.margins: Theme.s4
            implicitHeight: childrenRect.height
        }
    }
}
