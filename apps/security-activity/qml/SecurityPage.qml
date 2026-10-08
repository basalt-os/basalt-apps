// SPDX-License-Identifier: Apache-2.0
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import Basalt.Ui

// The Security overview: a verdict, then one card per item.
FocusScope {
    id: page
    signal openActivity()

    readonly property var sorted: {
        const l = SecurityStatus.items.slice();
        l.sort((a, b) => Items.rank(a.level) - Items.rank(b.level));
        return l;
    }
    readonly property int columns: width < 640 ? 1 : (width < 1180 ? 2 : 3)
    readonly property real margin: width < 480 ? Theme.s4 : Theme.s6

    // Keyboard: entering the page puts focus on its first card.
    function focusFirst() {
        const c = cards.itemAt(0);
        if (c)
            c.forceActiveFocus();
    }

    function showItem(item, from) {
        detail.item = item;
        detail.showTechnical = false;
        detail.returnFocus = from;
        detail.open();
    }

    C.ScrollView {
        id: scroll
        anchors.fill: parent
        contentWidth: availableWidth
        C.ScrollBar.horizontal.policy: C.ScrollBar.AlwaysOff

        ColumnLayout {
            width: scroll.availableWidth
            spacing: Theme.s4

            Item { implicitHeight: page.margin - Theme.s4 }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                spacing: Theme.s3
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.s1
                    Txt {
                        //: Page heading.
                        text: qsTr("Security")
                        role: "display"
                        Layout.fillWidth: true
                        Accessible.role: Accessible.Heading
                    }
                    Txt {
                        text: SecurityStatus.loadedAt !== ""
                              //: %1 is a relative time such as "5 minutes ago".
                              ? qsTr("Checked %1").arg(Fmt.ago(SecurityStatus.loadedAt))
                              : (SecurityStatus.loading ? qsTr("Checking") : "")
                        muted: true
                        Layout.fillWidth: true
                    }
                }
                Btn {
                    iconName: "refresh"
                    text: page.width < 480 ? "" : qsTr("Check again")
                    accessibleName: qsTr("Check again")
                    variant: "outline"
                    enabled: !SecurityStatus.loading
                    Layout.alignment: Qt.AlignTop
                    onClicked: { SecurityStatus.load(true); Ledger.loadStatus(); }
                }
            }

            Banner {
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                visible: SecurityStatus.doc !== null
                level: SecurityStatus.anyProblem ? "problem" : (SecurityStatus.attentionCount > 0 ? "attention" : "good")
                title: SecurityStatus.attentionCount === 0
                       ? qsTr("Your computer is well protected.")
                       : qsTr("%n item(s) need your attention.", "", SecurityStatus.attentionCount)
                text: (SecurityStatus.attentionCount === 0
                       ? qsTr("Everything below is in a good state. Select an item to learn what it does.")
                       : qsTr("Items that need attention come first. Select one to see what it means and what to do."))
                      + (SecurityStatus.acceptedCount > 0
                         //: Added to the overview banner: warnings the owner accepted are not counted.
                         ? " " + qsTr("%n risk(s) you accepted are not counted.", "", SecurityStatus.acceptedCount) : "")
            }
            Banner {
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                visible: SecurityStatus.doc === null && SecurityStatus.error !== ""
                level: "problem"
                title: qsTr("The security status is not available.")
                text: qsTr("The basalt-security-status service did not answer. It is part of this app's package; an administrator can start it with systemctl start basalt-security-status.")
            }

            GridLayout {
                id: grid
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                columns: page.columns
                columnSpacing: Theme.s4
                rowSpacing: Theme.s4
                Repeater {
                    id: cards
                    model: page.sorted
                    SecurityCard {
                        id: card
                        required property var modelData
                        item: modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        onExplain: page.showItem(card.modelData, card)
                    }
                }
            }

            Txt {
                visible: SecurityStatus.doc !== null && !SecurityStatus.admin
                text: qsTr("Some details, such as the names of waiting updates, are shown to administrators only.")
                muted: true
                role: "small"
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
            }
            Item { implicitHeight: page.margin }
        }
    }

    ItemDetail {
        id: detail
    }
}
