// SPDX-License-Identifier: Apache-2.0
import QtQuick
import QtQuick.Layouts
import Basalt.Ui
import BasaltSecurityActivity

// Export a signed copy of the records in view, then check it.
Sheet {
    id: s
    property string periodLabel: ""
    property var result: null
    property bool showOutput: false
    //: Dialog title.
    title: qsTr("Export a signed copy")

    Exporter { id: exporter }

    onOpened: { result = null; showOutput = false; }

    function filter() {
        const f = Ledger.filter();
        return { since: f.since || "", severity: f.severity || "", session: f.session || "" };
    }

    function keyText(k) {
        switch (k) {
        case "tpm": return qsTr("Signed with this computer's security chip key.");
        case "software":
        case "development": return qsTr("Signed with a key stored on this computer's disk (no security chip).");
        default: return "";
        }
    }

    ColumnLayout {
        width: parent.width
        spacing: Theme.s4

        Txt {
            text: qsTr("This saves the records you see now (the period and importance chosen on the Activity page) in one file, signed by this computer. Anyone can check later that nothing in it was changed, for example for an incident report.")
            Layout.fillWidth: true
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.s2
            FactRow { label: qsTr("Period"); value: s.periodLabel }
            FactRow { label: qsTr("Importance"); value: Ledger.minSeverity === "" ? qsTr("Everything") : qsTr("%1 and above").arg(Words.severityLabel(Ledger.minSeverity)) }
            FactRow { visible: Ledger.session !== ""; label: qsTr("Agent session"); value: Ledger.session; mono: true }
            FactRow { label: qsTr("Saved in"); value: AppInfo.displayPath(exporter.directory); mono: true }
        }
        Txt {
            text: qsTr("Search and the who filters are not applied: the file keeps every record of the period, so that it can be checked as a whole.")
            muted: true
            role: "small"
            Layout.fillWidth: true
        }

        Banner {
            visible: s.result !== null
            Layout.fillWidth: true
            level: !s.result || !s.result.ok || !s.result.verified ? "problem" : (s.result.chainVerified ? "good" : "attention")
            title: !s.result ? "" : (!s.result.ok ? qsTr("The export failed.")
                   : (s.result.verified ? qsTr("Saved and checked: the signature is valid.") : qsTr("Saved, but the check failed.")))
            text: !s.result ? "" : (!s.result.ok ? s.result.error
                  : qsTr("%n record(s) in %1.", "", s.result.records || 0).arg(AppInfo.displayPath(s.result.path)))
            Txt {
                visible: s.result && s.result.ok
                text: s.result ? s.keyText(s.result.keyKind) : ""
                Layout.fillWidth: true
            }
            Txt {
                visible: s.result && s.result.ok && !s.result.chainVerified
                text: qsTr("Note: the activity record did not verify when this was exported. Check its integrity on the Activity page.")
                Layout.fillWidth: true
            }
            Flow {
                visible: s.result && s.result.ok
                Layout.fillWidth: true
                spacing: Theme.s2
                Btn {
                    text: qsTr("Copy file path")
                    iconName: "copy"
                    variant: "outline"
                    onClicked: AppInfo.copyText(s.result.path)
                }
                Btn {
                    text: s.showOutput ? qsTr("Hide check output") : qsTr("Show check output")
                    iconName: s.showOutput ? "chevron-down" : "chevron"
                    onClicked: s.showOutput = !s.showOutput
                }
            }
            Txt {
                visible: s.showOutput && s.result
                text: s.result ? (s.result.verifyOutput || "") : ""
                role: "mono"
                Layout.fillWidth: true
            }
        }
    }

    footer: RowLayout {
        width: parent.width
        spacing: Theme.s2
        Item { Layout.fillWidth: true }
        Btn {
            text: qsTr("Close")
            onClicked: s.close()
        }
        Btn {
            text: exporter.busy ? qsTr("Exporting") : qsTr("Export and check")
            iconName: "export"
            variant: "primary"
            enabled: !exporter.busy
            onClicked: exporter.exportRecords(s.filter(), function (r) { s.result = r; })
        }
    }
}
