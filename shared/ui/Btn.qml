// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Controls.Basic as C
import Basalt.Ui

// Button in the shell's style: icon, text or both. Variants: ghost
// (default), primary, outline, danger. An icon-only button must set
// accessibleName (screen readers read it; it also becomes the tooltip).
C.Button {
    id: b
    property string iconName: ""
    property string variant: "ghost"
    property bool active: false
    property string accessibleName: text
    property real iconSize: Theme.fontSize * 1.6
    property bool alignLeft: false

    focusPolicy: Qt.StrongFocus
    hoverEnabled: true
    padding: text !== "" ? Theme.s2 : Theme.s2 * 0.75
    leftPadding: text !== "" ? Theme.s3 : padding
    rightPadding: text !== "" ? Theme.s3 + (iconName !== "" ? Theme.s1 : 0) : padding
    implicitHeight: Math.max(Theme.fontSize * 3.2, contentItem.implicitHeight + topPadding + bottomPadding)

    Accessible.role: Accessible.Button
    Accessible.name: accessibleName
    C.ToolTip.visible: text === "" && accessibleName !== "" && hovered
    C.ToolTip.text: accessibleName
    C.ToolTip.delay: 500

    readonly property color fg: variant === "primary" ? Theme.accentText
                                : (variant === "danger" ? "#ffffff" : (active ? Theme.accent : Theme.text))

    contentItem: Row {
        spacing: Theme.s2
        Icon {
            visible: b.iconName !== ""
            name: b.iconName
            size: b.iconSize
            color: b.enabled ? b.fg : Theme.textMuted
            anchors.verticalCenter: parent.verticalCenter
        }
        Txt {
            visible: b.text !== ""
            text: b.text
            color: b.enabled ? b.fg : Theme.textMuted
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
            font.weight: b.variant === "primary" || b.variant === "danger" ? Font.DemiBold : Font.Medium
            anchors.verticalCenter: parent.verticalCenter
            Accessible.ignored: true
        }
    }

    // Enter activates, like Space.
    Keys.onReturnPressed: b.clicked()
    Keys.onEnterPressed: b.clicked()

    background: Rectangle {
        radius: Theme.radiusSm
        color: {
            if (b.variant === "primary")
                return b.down ? Qt.darker(Theme.accent, 1.15) : (b.hovered ? Qt.lighter(Theme.accent, 1.08) : Theme.accent);
            if (b.variant === "danger")
                return b.down ? Qt.darker(Theme.danger, 1.15) : Theme.danger;
            if (b.active || b.checked)
                return Theme.accentSoft;
            return b.down ? Theme.pressed : (b.hovered ? Theme.hover : "transparent");
        }
        border.width: b.visualFocus ? 2 : (b.variant === "outline" ? 1 : 0)
        border.color: b.visualFocus ? Theme.focus : Theme.border
        opacity: b.enabled ? 1 : 0.6
        Behavior on color { ColorAnimation { duration: Theme.fast; easing.type: Theme.easing } }
    }
}
