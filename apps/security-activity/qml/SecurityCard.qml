// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Layouts
import Basalt.Ui

// One security item on the overview: icon, title, status, one sentence,
// its main action (Run audit, Check now, Ask the assistant) and "What does
// this mean?". The action button takes the keyboard after the card (Tab).
Card {
    id: c
    property var item: ({})
    signal explain()
    clickable: true
    //: Accessible name of a security card: item title, then its status.
    accessibleName: qsTr("%1: %2").arg(item.title || "").arg(badge.label)
    accessibleDescription: (item.summary || "") + (item.level === "accepted" ? " " + qsTr("You accepted this risk on %1 (%2).").arg(Fmt.date(item.acceptedAt)).arg(item.acceptedBy) : "")
    onClicked: explain()

    ColumnLayout {
        width: parent.width
        spacing: Theme.s3

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.s3
            Rectangle {
                implicitWidth: Theme.fontSize * 3.4
                implicitHeight: implicitWidth
                radius: Theme.radiusMd
                color: Theme.alpha(Theme.levelColor(c.item.level), Theme.dark ? 0.16 : 0.1)
                Icon {
                    anchors.centerIn: parent
                    name: c.item.icon || "info"
                    size: Theme.fontSize * 2
                    color: Theme.levelColor(c.item.level)
                }
            }
            Txt {
                text: c.item.title || ""
                font.weight: Font.DemiBold
                font.pointSize: Theme.fontLarge
                Layout.fillWidth: true
                Accessible.ignored: true
            }
            StatusBadge {
                id: badge
                level: c.item.level || "unknown"
                Layout.alignment: Qt.AlignTop
                Accessible.ignored: true
            }
        }
        Txt {
            text: c.item.summary || ""
            muted: true
            Layout.fillWidth: true
            Accessible.ignored: true
        }
        Txt {
            visible: c.item.level === "accepted"
            //: On a security card whose warning the owner accepted. %1 is a date, %2 an account name.
            text: visible ? qsTr("You accepted this risk on %1 (%2).").arg(Fmt.date(c.item.acceptedAt)).arg(c.item.acceptedBy) : ""
            role: "small"
            color: Theme.accepted
            Layout.fillWidth: true
        }
        // The card's main action, right here (the explanation lists all).
        ProposalButton {
            visible: c.item.actions !== undefined && c.item.actions.length > 0 && c.item.level !== "accepted"
            action: visible ? c.item.actions[0] : ({})
            compact: true
        }
        Btn {
            //: Opens the explanation of a security item.
            text: qsTr("What does this mean?")
            iconName: "help"
            iconSize: Theme.fontSize * 1.4
            Layout.leftMargin: -Theme.s2
            focusPolicy: Qt.NoFocus
            Accessible.ignored: true
            onClicked: c.explain()
        }
    }
}
