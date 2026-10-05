// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import Basalt.Ui

// Security and Activity. Wide windows get a side rail; narrow ones (a
// phone-sized or tiled window) get tabs under the title. Keyboard: Ctrl+1
// and Ctrl+2 switch sections, F5 checks again, Ctrl+F searches activity.
C.ApplicationWindow {
    id: win
    width: 1180
    height: 800
    minimumWidth: 320
    minimumHeight: 420
    visible: true
    //: Window title and app name.
    title: qsTr("Security and Activity")
    color: Theme.bg

    readonly property bool narrow: width < 720
    property int section: 0
    onSectionChanged: section === 0 ? security.focusFirst() : activity.focusList()

    function refresh() {
        SecurityStatus.load(true);
        Ledger.load();
    }

    Component.onCompleted: {
        SecurityStatus.load(false);
        Ledger.load();
    }

    Shortcut { sequence: "Ctrl+1"; onActivated: win.section = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.section = 1 }
    Shortcut { sequences: [StandardKey.Refresh]; onActivated: win.refresh() }
    Shortcut { sequences: [StandardKey.Find]; onActivated: { win.section = 1; activity.focusSearch(); } }
    Shortcut { sequences: [StandardKey.Quit]; onActivated: Qt.quit() }

    font.family: Theme.fontFamily
    font.pointSize: Theme.fontSize

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Side rail (wide windows).
        Rectangle {
            visible: !win.narrow
            Layout.fillHeight: true
            implicitWidth: 240
            color: Theme.surface
            Accessible.role: Accessible.PageTabList
            //: Name of the navigation between the app's sections.
            Accessible.name: qsTr("Sections")

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Theme.s4
                spacing: Theme.s1

                RowLayout {
                    spacing: Theme.s2
                    Layout.bottomMargin: Theme.s4
                    Layout.fillWidth: true
                    Icon { name: "shield-check"; size: Theme.fontSize * 2.4; color: Theme.accent }
                    Txt {
                        text: win.title
                        font.weight: Font.DemiBold
                        font.pointSize: Theme.fontLarge
                        Layout.fillWidth: true
                        Accessible.role: Accessible.Heading
                    }
                }
                NavItem {
                    text: qsTr("Security")
                    iconName: "shield"
                    selected: win.section === 0
                    count: SecurityStatus.attentionCount
                    Layout.fillWidth: true
                    onClicked: win.section = 0
                }
                NavItem {
                    text: qsTr("Activity")
                    iconName: "activity"
                    selected: win.section === 1
                    Layout.fillWidth: true
                    onClicked: win.section = 1
                }
                Item { Layout.fillHeight: true }
                Txt {
                    text: SecurityStatus.doc && SecurityStatus.doc.host ? SecurityStatus.doc.host : ""
                    role: "small"
                    muted: true
                    Layout.fillWidth: true
                    //: Accessible name of the computer name shown under the navigation.
                    Accessible.name: qsTr("Computer: %1").arg(text)
                }
            }
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.border }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Title and tabs (narrow windows).
            ColumnLayout {
                visible: win.narrow
                Layout.fillWidth: true
                Layout.margins: Theme.s3
                spacing: Theme.s2
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.s2
                    Icon { name: "shield-check"; size: Theme.fontSize * 2; color: Theme.accent }
                    Txt {
                        text: win.title
                        font.weight: Font.DemiBold
                        font.pointSize: Theme.fontLarge
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        wrapMode: Text.NoWrap
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: tabs.implicitHeight + Theme.s1 * 2
                    radius: Theme.radiusMd
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.border
                    Accessible.role: Accessible.PageTabList
                    Accessible.name: qsTr("Sections")
                    RowLayout {
                        id: tabs
                        anchors.fill: parent
                        anchors.margins: Theme.s1
                        spacing: Theme.s1
                        NavItem {
                            text: qsTr("Security")
                            iconName: "shield"
                            compact: true
                            selected: win.section === 0
                            count: SecurityStatus.attentionCount
                            Layout.fillWidth: true
                            onClicked: win.section = 0
                        }
                        NavItem {
                            text: qsTr("Activity")
                            iconName: "activity"
                            compact: true
                            selected: win.section === 1
                            Layout.fillWidth: true
                            onClicked: win.section = 1
                        }
                    }
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: win.section
                SecurityPage {
                    id: security
                    focus: win.section === 0
                }
                ActivityPage {
                    id: activity
                    focus: win.section === 1
                }
            }
        }
    }
}
