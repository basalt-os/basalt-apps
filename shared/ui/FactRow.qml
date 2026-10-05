// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Layouts
import Basalt.Ui

// One "label: value" line of a details list. Stacks the value under the
// label when the row is narrow.
GridLayout {
    id: r
    property string label: ""
    property string value: ""
    property bool mono: false
    property bool narrow: width < 420
    columns: narrow ? 1 : 2
    columnSpacing: Theme.s3
    rowSpacing: Theme.s1 * 0.5
    Layout.fillWidth: true

    Txt {
        text: r.label
        muted: true
        Layout.preferredWidth: r.narrow ? -1 : Math.min(r.width * 0.38, 220)
        Layout.fillWidth: r.narrow
        Layout.alignment: Qt.AlignTop
        Accessible.ignored: true
    }
    Txt {
        text: r.value
        role: r.mono ? "mono" : "body"
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        textFormat: Text.PlainText
        // One accessible line for the pair: "Label: value".
        //: How a screen reader reads one detail line: a label, then its value.
        Accessible.name: qsTr("%1: %2").arg(r.label).arg(r.value)
    }
}
