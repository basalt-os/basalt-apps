// SPDX-License-Identifier: Apache-2.0
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import Basalt.Ui

// The Activity timeline: what agents, the assistant, administrators and
// the system did, newest first, with filters, search, a detail view, the
// integrity check and signed exports.
FocusScope {
    id: page

    property string whoFilter: ""        // "", agent, assistant, admin, system
    property bool refusedOnly: false
    property string search: ""
    property int selectedSeq: -1
    readonly property bool split: width >= 1100
    readonly property real margin: width < 480 ? Theme.s4 : Theme.s6

    function focusSearch() { searchField.forceActiveFocus(); }
    function focusList() { list.forceActiveFocus(); }

    // Scroll the filter row just enough for the focused chip to show.
    function reveal(chip) {
        const f = chipsFlick;
        if (chip.x < f.contentX)
            f.contentX = chip.x;
        else if (chip.x + chip.width > f.contentX + f.width)
            f.contentX = Math.min(chip.x + chip.width - f.width, f.contentWidth - f.width);
    }

    function periodLabel(p) {
        switch (p) {
        case "today": return qsTr("Today");
        case "7d": return qsTr("Last 7 days");
        case "30d": return qsTr("Last 30 days");
        default: return qsTr("Everything");
        }
    }

    // Records by sequence number, for the delegates and the detail view.
    property var bySeq: ({})
    property int shownCount: 0

    function rebuild() {
        const map = {};
        const q = page.search.trim().toLowerCase();
        recModel.clear();
        const recs = Ledger.records;
        let n = 0;
        for (let i = 0; i < recs.length; i++) {
            const r = recs[i];
            map[r.seq] = r;
            if (page.whoFilter !== "" && Words.who(r) !== page.whoFilter)
                continue;
            if (page.refusedOnly && r.outcome !== "denied" && r.outcome !== "error")
                continue;
            if (q !== "" && Words.haystack(r).indexOf(q) < 0)
                continue;
            recModel.append({ seq: r.seq, day: Fmt.dayKey(r.time) });
            n++;
        }
        page.bySeq = map;
        page.shownCount = n;
        // Side by side, the newest shown record is selected until the
        // person picks one (and again when a filter hides the pick).
        if (page.split && n > 0 && !page.isShown(page.selectedSeq))
            page.selectedSeq = recModel.get(0).seq;
    }

    function isShown(seq) {
        for (let i = 0; i < recModel.count; i++)
            if (recModel.get(i).seq === seq)
                return true;
        return false;
    }

    function select(seq, from) {
        page.selectedSeq = seq;
        if (!page.split) {
            sheet.returnFocus = from;
            sheet.open();
        }
    }

    ListModel { id: recModel }

    Connections {
        target: Ledger
        function onChanged() { page.rebuild(); }
    }
    onSplitChanged: if (split && recModel.count > 0 && !isShown(selectedSeq)) selectedSeq = recModel.get(0).seq
    onWhoFilterChanged: rebuild()
    onRefusedOnlyChanged: rebuild()
    onSearchChanged: searchTimer.restart()
    Timer { id: searchTimer; interval: 200; onTriggered: page.rebuild() }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: page.split ? page.width * 0.6 : page.width
            spacing: Theme.s3

            Item { implicitHeight: page.margin - Theme.s3 }

            // Heading and the two record-wide actions.
            GridLayout {
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                columns: page.width < 560 ? 1 : 2
                columnSpacing: Theme.s3
                rowSpacing: Theme.s2
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.s1
                    Txt {
                        //: Page heading.
                        text: qsTr("Activity")
                        role: "display"
                        Layout.fillWidth: true
                        Accessible.role: Accessible.Heading
                    }
                    Txt {
                        text: qsTr("What AI agents, the assistant, administrators and the system did on this computer.")
                        muted: true
                        Layout.fillWidth: true
                    }
                }
                Flow {
                    spacing: Theme.s2
                    Layout.alignment: page.width < 560 ? Qt.AlignLeft : (Qt.AlignRight | Qt.AlignTop)
                    Btn {
                        text: Ledger.verifying ? qsTr("Checking") : qsTr("Check integrity")
                        iconName: "seal"
                        variant: "outline"
                        enabled: !Ledger.verifying && Ledger.reachable
                        Accessible.description: qsTr("Checks that no record was changed or removed")
                        onClicked: Ledger.runVerify()
                    }
                    Btn {
                        text: qsTr("Export")
                        iconName: "export"
                        variant: "outline"
                        enabled: Ledger.reachable
                        Accessible.description: qsTr("Saves a signed copy of these records")
                        onClicked: { exportSheet.returnFocus = this; exportSheet.periodLabel = page.periodLabel(Ledger.period); exportSheet.open(); }
                    }
                }
            }

            Banner {
                visible: Ledger.verify !== null
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                level: Ledger.verify && Ledger.verify.ok ? "good" : "problem"
                title: Ledger.verify && Ledger.verify.ok
                       ? qsTr("The activity record is intact.")
                       : qsTr("The activity record was changed or damaged.")
                text: {
                    const v = Ledger.verify;
                    if (!v)
                        return "";
                    const sm = v.summary || {};
                    if (v.ok)
                        return qsTr("All %n record(s) are linked and unchanged, from record %1 to %2.", "", sm.records || 0)
                            .arg(Fmt.num(sm.first_seq)).arg(Fmt.num(sm.last_seq));
                    //: %1 is the technical reason, in English.
                    return qsTr("The check stopped at a record that does not match: %1. Export a signed copy and tell an administrator.").arg(v.error);
                }
                Txt {
                    visible: Ledger.verify && Ledger.verify.ok && Ledger.verify.summary && Ledger.verify.summary.expired_up_to > 0
                    text: Ledger.verify && Ledger.verify.summary ? qsTr("Older records, up to %1, were removed by the keeping policy; the record itself says so.").arg(Fmt.num(Ledger.verify.summary.expired_up_to)) : ""
                    Layout.fillWidth: true
                }
            }

            Banner {
                visible: !Ledger.reachable
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                level: "problem"
                title: qsTr("The activity record is not available.")
                text: qsTr("The basalt-ledger service did not answer. An administrator can start it with systemctl start basalt-ledger.")
            }

            SearchField {
                id: searchField
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                placeholderText: qsTr("Search activity")
                onTextChanged: page.search = text
            }

            // Filters: who, period, refused only, importance.
            Flickable {
                id: chipsFlick
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                implicitHeight: chips.implicitHeight
                contentWidth: chips.implicitWidth
                clip: true
                interactive: contentWidth > width
                boundsBehavior: Flickable.StopAtBounds
                Accessible.role: Accessible.Grouping
                Accessible.name: qsTr("Filters")
                Row {
                    id: chips
                    spacing: Theme.s2
                    Repeater {
                        model: [
                            { k: "", label: qsTr("Everyone"), icon: "" },
                            { k: "agent", label: qsTr("Agents"), icon: "robot" },
                            { k: "assistant", label: qsTr("Assistant"), icon: "spark" },
                            { k: "admin", label: qsTr("Administrators"), icon: "key" },
                            { k: "system", label: qsTr("System"), icon: "gear" }
                        ]
                        Chip {
                            id: whoChip
                            required property var modelData
                            text: modelData.label
                            iconName: modelData.icon
                            selected: page.whoFilter === modelData.k
                            onClicked: page.whoFilter = modelData.k
                            onActiveFocusChanged: if (activeFocus) page.reveal(whoChip)
                        }
                    }
                    Rectangle { width: 1; height: parent.height * 0.7; anchors.verticalCenter: parent.verticalCenter; color: Theme.border }
                    Repeater {
                        model: ["today", "7d", "30d", "all"]
                        Chip {
                            id: periodChip
                            required property var modelData
                            text: page.periodLabel(modelData)
                            selected: Ledger.period === modelData
                            onClicked: Ledger.period = modelData
                            onActiveFocusChanged: if (activeFocus) page.reveal(periodChip)
                        }
                    }
                    Rectangle { width: 1; height: parent.height * 0.7; anchors.verticalCenter: parent.verticalCenter; color: Theme.border }
                    Chip {
                        id: refusedChip
                        text: qsTr("Refused or failed")
                        iconName: "warning"
                        selected: page.refusedOnly
                        onClicked: page.refusedOnly = !page.refusedOnly
                        onActiveFocusChanged: if (activeFocus) page.reveal(refusedChip)
                    }
                    Chip {
                        id: warnChip
                        text: qsTr("Warnings only")
                        selected: Ledger.minSeverity === "warning"
                        onClicked: Ledger.minSeverity = Ledger.minSeverity === "warning" ? "" : "warning"
                        onActiveFocusChanged: if (activeFocus) page.reveal(warnChip)
                    }
                }
            }

            Banner {
                visible: Ledger.session !== ""
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                level: "info"
                iconName: "filter"
                title: qsTr("Showing one agent session: %1").arg(Ledger.session)
                Btn {
                    text: qsTr("Show all sessions")
                    variant: "outline"
                    onClicked: Ledger.session = ""
                }
            }

            Flow {
                Layout.fillWidth: true
                Layout.leftMargin: page.margin
                Layout.rightMargin: page.margin
                visible: Ledger.reachable
                spacing: Theme.s1
                Txt {
                    text: qsTr("%n record(s) shown.", "", page.shownCount)
                    role: "small"
                    muted: true
                }
                Txt {
                    visible: Ledger.status !== null && !Ledger.status.sees_all
                    width: Math.min(implicitWidth, parent.width)
                    text: qsTr("You see the activity of your own account; administrators can see everyone's with basalt-ledger --all.")
                    role: "small"
                    muted: true
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: page.margin - Theme.s2
                Layout.rightMargin: page.margin - Theme.s2
                clip: true
                model: recModel
                spacing: Theme.s1
                activeFocusOnTab: true
                keyNavigationEnabled: true
                currentIndex: -1
                reuseItems: true
                boundsBehavior: Flickable.StopAtBounds
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Activity records")
                C.ScrollBar.vertical: C.ScrollBar {}

                section.property: "day"
                section.criteria: ViewSection.FullString
                section.delegate: Txt {
                    required property string section
                    width: ListView.view ? ListView.view.width : 0
                    text: Fmt.dayTitle(section)
                    role: "label"
                    muted: true
                    topPadding: Theme.s3
                    bottomPadding: Theme.s1
                    leftPadding: Theme.s2
                    Accessible.role: Accessible.Heading
                }

                delegate: RecordRow {
                    required property int seq
                    required property int index
                    width: ListView.view.width
                    record: page.bySeq[seq] || ({})
                    selected: page.selectedSeq === seq
                    current: ListView.isCurrentItem
                    onActivated: { list.currentIndex = index; page.select(seq, list); }
                }

                Keys.onReturnPressed: if (list.currentIndex >= 0) page.select(recModel.get(list.currentIndex).seq, list)
                Keys.onEnterPressed: if (list.currentIndex >= 0) page.select(recModel.get(list.currentIndex).seq, list)
                onActiveFocusChanged: if (list.activeFocus && list.currentIndex < 0 && list.count > 0) list.currentIndex = 0

                Txt {
                    anchors.centerIn: parent
                    width: parent.width * 0.8
                    horizontalAlignment: Text.AlignHCenter
                    visible: list.count === 0 && Ledger.reachable && !Ledger.loading
                    text: Ledger.records.length === 0 ? qsTr("Nothing was recorded in this period.") : qsTr("No record matches the filters.")
                    muted: true
                }
            }
        }

        // Wide windows: the detail stays beside the list.
        Rectangle {
            visible: page.split
            Layout.fillHeight: true
            implicitWidth: 1
            color: Theme.border
        }
        C.ScrollView {
            id: side
            visible: page.split
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: page.width * 0.4
            contentWidth: availableWidth
            C.ScrollBar.horizontal.policy: C.ScrollBar.AlwaysOff
            ColumnLayout {
                width: side.availableWidth
                spacing: Theme.s4
                Item { implicitHeight: page.margin - Theme.s4 }
                Txt {
                    visible: page.selectedSeq < 0
                    text: qsTr("Select a record to see what happened, who did it and when.")
                    muted: true
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.s6
                    Layout.rightMargin: Theme.s6
                }
                Txt {
                    visible: page.selectedSeq >= 0
                    //: Heading of the record detail panel.
                    text: qsTr("Record details")
                    role: "title"
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.s6
                    Layout.rightMargin: Theme.s6
                    Accessible.role: Accessible.Heading
                }
                RecordDetail {
                    visible: page.selectedSeq >= 0
                    record: page.bySeq[page.selectedSeq] || null
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.s6
                    Layout.rightMargin: Theme.s6
                    onShowSession: s => Ledger.session = s
                }
                Item { implicitHeight: Theme.s6 }
            }
        }
    }

    // Narrow windows: the detail opens over the list.
    Sheet {
        id: sheet
        title: qsTr("Record details")
        RecordDetail {
            width: parent.width
            record: page.bySeq[page.selectedSeq] || null
            onShowSession: s => { Ledger.session = s; sheet.close(); }
        }
    }

    ExportSheet { id: exportSheet }
}
