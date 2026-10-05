// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Layouts
import Basalt.Ui

// "What does this mean?": one security item explained.
Sheet {
    id: d
    property var item: null
    property bool showTechnical: false
    title: item ? item.title : ""

    ColumnLayout {
        width: parent.width
        spacing: Theme.s4

        RowLayout {
            spacing: Theme.s3
            Layout.fillWidth: true
            StatusBadge { level: d.item ? d.item.level : "unknown" }
            Item { Layout.fillWidth: true }
        }
        Txt {
            text: d.item ? d.item.summary : ""
            role: "large"
            Layout.fillWidth: true
        }

        Section {
            //: Heading in the explanation of a security item.
            title: qsTr("What this is")
            body: d.item ? d.item.what : ""
        }
        Section {
            title: qsTr("Why it matters")
            body: d.item ? d.item.why : ""
        }

        ColumnLayout {
            visible: d.item && d.item.facts.length > 0
            Layout.fillWidth: true
            spacing: Theme.s2
            Txt {
                //: Heading over the current facts of a security item.
                text: qsTr("Right now")
                role: "label"
                muted: true
                Layout.fillWidth: true
                Accessible.role: Accessible.Heading
            }
            Repeater {
                model: d.item ? d.item.facts : []
                FactRow {
                    required property var modelData
                    label: modelData.label
                    value: modelData.value
                    mono: modelData.mono === true
                    Layout.fillWidth: true
                }
            }
        }

        Section {
            title: qsTr("What to do")
            body: d.item ? d.item.todo : ""
        }
        Repeater {
            model: d.item ? d.item.actions : []
            ProposalButton {
                required property var modelData
                action: modelData
            }
        }

        ColumnLayout {
            visible: d.item && d.item.technical.length > 0
            Layout.fillWidth: true
            spacing: Theme.s2
            Btn {
                text: d.showTechnical ? qsTr("Hide technical details") : qsTr("Show technical details")
                iconName: d.showTechnical ? "chevron-down" : "chevron"
                Accessible.description: qsTr("For administrators and support")
                onClicked: d.showTechnical = !d.showTechnical
            }
            Repeater {
                model: d.showTechnical && d.item ? d.item.technical : []
                FactRow {
                    required property var modelData
                    label: modelData.label
                    value: modelData.value
                    mono: true
                    Layout.fillWidth: true
                }
            }
        }
        Item { implicitHeight: Theme.s2 }
    }

    component Section: ColumnLayout {
        property string title: ""
        property string body: ""
        visible: body !== ""
        Layout.fillWidth: true
        spacing: Theme.s1
        Txt {
            text: parent.title
            role: "label"
            muted: true
            Layout.fillWidth: true
            Accessible.role: Accessible.Heading
        }
        Txt {
            text: parent.body
            Layout.fillWidth: true
            lineHeight: 1.15
        }
    }
}
