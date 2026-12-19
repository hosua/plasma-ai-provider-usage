/*
    SPDX-FileCopyrightText: 2026 izll
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasma5support as Plasma5Support
import "usageparse.js" as UsageParse

KCM.SimpleKCM {
    id: configPage

    property string cfg_language
    property bool cfg_opencodeEnabled
    property int cfg_opencodeRefreshInterval
    property bool cfg_opencodeShowRolling
    property bool cfg_opencodeShowWeekly
    property bool cfg_opencodeShowMonthly
    property string cfg_opencodePanelIcon
    property bool cfg_opencodeNotifications
    property string cfg_opencodeProcessVisibility

    // Detected state, read once when the page opens through the CLI's own
    // `opencode api experimental.usage.limits` (same script as the widget).
    property string detectedState: "idle"
    property string detectedCli: ""
    property string detectedWorkspace: ""
    property string detectedError: ""
    property bool detectedDone: false

    readonly property string detectScriptPath: Qt.resolvedUrl("../scripts/opencode_usage.sh").toString().replace("file://", "")
    readonly property string detectCmd: "sh '" + detectScriptPath.replace(/'/g, "'\\''") + "'"

    // Translation helper
    Translations {
        id: trans
        currentLanguage: cfg_language || "system"
    }

    function tr(text) { return trans.tr(text); }

    function detectedSummary() {
        if (!detectedDone) return tr("Checking...")
        if (detectedState === "nocli") return tr("OpenCode CLI not found")
        if (detectedState === "signedout") return tr("Not signed in")
        if (detectedState === "nogo") return tr("No OpenCode Go plan")
        if (detectedState === "ok") return tr("Signed in")
        return tr("Error:") + " " + detectedError
    }

    Plasma5Support.DataSource {
        id: detectRunner
        engine: "executable"
        interval: 0
        connectedSources: []

        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            var r = UsageParse.parseOpenCodeRun(data["stdout"] || "")
            configPage.detectedState = r.state
            configPage.detectedCli = r.cliPath || ""
            configPage.detectedWorkspace = r.workspaceName || ""
            configPage.detectedError = r.error || ""
            configPage.detectedDone = true
        }
    }

    Component.onCompleted: detectRunner.connectSource(configPage.detectCmd)

    Kirigami.FormLayout {
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: tr("OpenCode Go")
        }

        QQC2.CheckBox {
            text: tr("Show OpenCode usage")
            checked: cfg_opencodeEnabled
            onCheckedChanged: cfg_opencodeEnabled = checked
        }

        RowLayout {
            Kirigami.FormData.label: tr("Refresh interval:")

            QQC2.SpinBox {
                id: opencodeRefreshSpin
                from: 30
                to: 3600
                stepSize: 10
                value: cfg_opencodeRefreshInterval
                onValueChanged: {
                    cfg_opencodeRefreshInterval = value
                }
            }

            QQC2.Label {
                text: tr("seconds")
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: tr("Display")
        }

        QQC2.CheckBox {
            text: tr("Rolling (5h)")
            checked: cfg_opencodeShowRolling
            onCheckedChanged: cfg_opencodeShowRolling = checked
        }

        QQC2.CheckBox {
            text: tr("Weekly")
            checked: cfg_opencodeShowWeekly
            onCheckedChanged: cfg_opencodeShowWeekly = checked
        }

        QQC2.CheckBox {
            text: tr("Monthly")
            checked: cfg_opencodeShowMonthly
            onCheckedChanged: cfg_opencodeShowMonthly = checked
        }

        QQC2.CheckBox {
            Kirigami.FormData.label: tr("Notifications:")
            text: tr("Threshold and reset notifications")
            checked: cfg_opencodeNotifications
            onCheckedChanged: cfg_opencodeNotifications = checked
        }

        QQC2.ComboBox {
            Kirigami.FormData.label: tr("Panel icon:")
            model: [tr("OpenCode"), tr("Tile")]
            currentIndex: (cfg_opencodePanelIcon || "opencode") === "tile" ? 1 : 0
            onActivated: function(index) { cfg_opencodePanelIcon = index === 1 ? "tile" : "opencode" }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: tr("Visibility")
        }

        QQC2.ComboBox {
            Kirigami.FormData.label: tr("When OpenCode is not running:")
            model: [tr("Always show full widget"), tr("Hide usage, only show icon"), tr("Fully hide widget")]
            currentIndex: cfg_opencodeProcessVisibility === "hide_usage" ? 1
                : cfg_opencodeProcessVisibility === "fully_hidden" ? 2 : 0
            onActivated: function(index) {
                var values = ["always", "hide_usage", "fully_hidden"]
                cfg_opencodeProcessVisibility = values[index]
            }
        }

        QQC2.Label {
            Kirigami.FormData.label: tr("Detected:")
            text: configPage.detectedSummary()
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }

        QQC2.Label {
            visible: configPage.detectedWorkspace !== ""
            Kirigami.FormData.label: tr("Workspace:")
            text: configPage.detectedWorkspace
            elide: Text.ElideMiddle
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }

        QQC2.Label {
            visible: configPage.detectedCli !== ""
            Kirigami.FormData.label: tr("CLI:")
            text: configPage.detectedCli
            elide: Text.ElideMiddle
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }
    }
}
