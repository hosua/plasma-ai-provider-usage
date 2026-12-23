/*
    SPDX-FileCopyrightText: 2025 izll
    SPDX-FileCopyrightText: 2026 Hody
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "usageparse.js" as UsageParse

Item {
    id: full
    clip: true

    readonly property color accent: "#D97757"
    readonly property color cardColor: Qt.alpha(Kirigami.Theme.textColor, 0.07)

    property double footerNow: Date.now()

    Timer {
        interval: 1000
        running: full.visible
        repeat: true
        onTriggered: full.footerNow = Date.now()
    }


    readonly property double activeLastSuccess: root.noProviderUsage ? 0
        : (root.claudeShown && root.opencodeHasUsage
            ? Math.max(root.lastSuccessTime, root.opencode.lastUpdated)
            : (root.claudeShown ? root.lastSuccessTime : root.opencode.lastUpdated))
    // One shared interval drives every provider's usage polling.
    readonly property real intervalMs: Math.max(1, Plasmoid.configuration.refreshInterval || 5) * 60000
    readonly property double nextPollTime: {
        if (root.claudeShown && root.opencodeHasUsage)
            return Math.max(root.lastFetchTime, root.opencode.lastFetchTime) + full.intervalMs
        if (root.claudeShown) return root.lastFetchTime + full.intervalMs
        if (root.opencodeHasUsage) return root.opencode.lastFetchTime + full.intervalMs
        return 0
    }

    readonly property string statusText: {
        if (root.noProviderUsage) return ""
        // An error with nothing loaded yet is shown by its card, not as "Loading..."
        if (full.activeLastSuccess <= 0)
            return root.claudeShown && root.hasKnownError && !root.isLoading ? "" : i18n.tr("Loading...")
        var ago = Math.max(0, Math.floor((full.footerNow - full.activeLastSuccess) / 1000))
        var duration
        if (ago < 60) duration = ago + "s"
        else if (ago < 3600) duration = Math.floor(ago / 60) + "m"
        else duration = Math.floor(ago / 3600) + "h " + Math.floor((ago % 3600) / 60) + "m"
        var text = i18n.tr("Updated {duration} ago").replace("{duration}", duration)
        var nextPoll = full.nextPollTime
        if (ago >= 60 && nextPoll > full.footerNow && !(root.claudeShown && root.hasRateLimitError)) {
            var untilMin = Math.ceil((nextPoll - full.footerNow) / 60000)
            text += " · " + i18n.tr("Next update in {duration}").replace("{duration}", untilMin + "m")
        }
        return text
    }

    // Fixed width based on the grid unit; wide enough for the compact cards
    // (label + bar + percent + countdown, and token rows with icons).
    Layout.minimumWidth: Kirigami.Units.gridUnit * 22
    Layout.preferredWidth: Kirigami.Units.gridUnit * 26
    readonly property bool scrollable: Plasmoid.configuration.scrollableContent === true
    Layout.minimumHeight: full.scrollable ? Kirigami.Units.gridUnit * 4 : (mainColumn.implicitHeight + Kirigami.Units.smallSpacing * 2)
    Layout.preferredHeight: mainColumn.implicitHeight + Kirigami.Units.smallSpacing * 2

    readonly property int barHeight: Math.round(6 * root.metricsScale)
    // Shared label column for the compact provider cards (Claude and OpenCode).
    readonly property real usageLabelWidth: Kirigami.Units.gridUnit * 5.5

    property var cardOrder: []

    function parseCardOrder() {
        cardOrder = UsageParse.cardOrder(Plasmoid.configuration.cardOrder)
    }

    Component.onCompleted: parseCardOrder()
    Connections {
        target: Plasmoid.configuration
        function onCardOrderChanged() { full.parseCardOrder() }
    }

    function isCardContentVisible(cardId) {
        switch (cardId) {
            case "account": return root.accountEmail !== "" || root.planName !== ""
            case "usage": return root.claudeMeterShown
            case "models": return false
            case "extra": return root.extraVisible
            case "tokens": return root.hasTokenStats
            case "opencode": return root.opencodeHasUsage
            case "trend": return root.hasTrend
            case "installations": return root.installationGroups.length > 0
            case "links": return root.parsedQuickLinks.length > 0
            default: return true
        }
    }

    property var cardComponents: ({
        "account": cardAccountComp,
        "usage": cardUsageComp,
        "extra": cardExtraComp,
        "tokens": cardTokensComp,
        "opencode": cardOpencodeComp,
        "trend": cardTrendComp,
        "installations": cardInstallationsComp,
        "links": cardLinksComp
    })

    // ===== Card Component definitions =====

    Component {
        id: cardAccountComp
        Rectangle {
            visible: root.accountEmail !== "" || root.planName !== ""
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius
            color: full.cardColor
            implicitHeight: visible ? accountInner.implicitHeight + Kirigami.Units.mediumSpacing * 2 : 0

            ColumnLayout {
                id: accountInner
                anchors.fill: parent
                anchors.margins: Kirigami.Units.mediumSpacing
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.2; font.bold: true; opacity: 0.55
                    text: i18n.tr("Account")
                }

                RowLayout {
                    visible: root.accountEmail !== ""
                    Layout.fillWidth: true
                    PlasmaComponents.Label { text: i18n.tr("Email"); opacity: 0.65 }
                    PlasmaComponents.Label {
                        text: root.accountEmail
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        horizontalAlignment: Text.AlignRight
                    }
                }

                RowLayout {
                    visible: root.planName !== ""
                    Layout.fillWidth: true
                    PlasmaComponents.Label { text: i18n.tr("Plan"); opacity: 0.65 }
                    PlasmaComponents.Label {
                        text: root.planName
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
    }

    Component {
        id: cardUsageComp
        Rectangle {
            visible: true
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius
            color: full.cardColor
            implicitHeight: visible ? usageInner.implicitHeight + Kirigami.Units.mediumSpacing * 2 : 0

            ColumnLayout {
                id: usageInner
                anchors.fill: parent
                anchors.margins: Kirigami.Units.mediumSpacing
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        source: (Plasmoid.configuration.panelIcon || "claude") === "tile"
                            ? Qt.resolvedUrl("../icons/claude-tile.svg")
                            : Qt.resolvedUrl("../icons/claude.svg")
                        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    PlasmaComponents.Label {
                        text: i18n.tr("Claude Code")
                        font.bold: true
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                    }
                    PlasmaComponents.Button {
                        visible: root.claudeUsageUrl !== ""
                        text: i18n.tr("Usage page")
                        icon.name: "internet-web-browser"
                        onClicked: Qt.openUrlExternally(root.claudeUsageUrl)
                    }
                }

                ModelRow {
                    visible: Plasmoid.configuration.showSession !== false
                    label: i18n.tr("Session (5hr)") + (root.sessionActive ? " ●" : "")
                    labelWidth: full.usageLabelWidth
                    percent: root.shown(root.sessionUsagePercent)
                    barColor: root.getUsageColor(root.sessionUsagePercent,
                        root.useTimeAware ? root.sessionTimePct : undefined, root.sessionSeverity)
                    barHeight: full.barHeight
                    note: root.sessionIdle || root.sessionResetTime === null
                        ? i18n.tr("Not started")
                        : root.formatTimeRemaining(root.sessionResetTime)
                    opacity: root.isStale ? 0.6 : 1.0
                }

                ModelRow {
                    visible: Plasmoid.configuration.showWeekly !== false
                    label: i18n.tr("Weekly (7day)") + (root.weeklyActive ? " ●" : "")
                    labelWidth: full.usageLabelWidth
                    percent: root.shown(root.weeklyUsagePercent)
                    barColor: root.getUsageColor(root.weeklyUsagePercent,
                        root.useTimeAware ? root.weeklyTimePct : undefined, root.weeklySeverity)
                    barHeight: full.barHeight
                    note: root.weeklyResetTime !== null
                        ? root.formatTimeRemaining(root.weeklyResetTime) : ""
                    opacity: root.isStale ? 0.6 : 1.0
                }

                Repeater {
                    model: root.modelUsage.length > 0 ? root.modelUsage : root.modelLimits

                    delegate: ModelRow {
                        required property var modelData
                        visible: root.modelUsage.length > 0
                            ? root.isModelUsageShown(modelData)
                            : root.isModelShownInPanel(modelData.label)
                        label: root.modelUsage.length > 0
                            ? modelData.name
                            : modelData.label + (modelData.isActive ? " ●" : "")
                        labelWidth: full.usageLabelWidth
                        percent: root.shown(modelData.percent)
                        barColor: (root.modelUsage.length > 0 && modelData.key === "fable")
                            ? "#D97757"
                            : root.getUsageColor(modelData.percent,
                                root.useTimeAware ? root.weeklyTimePct : undefined, modelData.severity)
                        barHeight: full.barHeight
                        note: root.modelUsage.length > 0 ? "" : root.limitResetNote(modelData)
                        opacity: root.isStale ? 0.6 : 1.0
                    }
                }

                ModelRow {
                    visible: root.dailyTarget !== null
                    label: i18n.tr("Today")
                    labelWidth: full.usageLabelWidth
                    percent: root.dailyTargetShown
                    percentText: root.dailyTargetText
                    barColor: root.dailyTargetColor
                    barHeight: full.barHeight
                    note: root.dailyTarget
                        ? i18n.tr("Target:") + " " + Math.round(root.dailyTarget.target) + "%" : ""
                    opacity: root.isStale ? 0.6 : 1.0
                }
            }
        }
    }

    Component {
        id: cardExtraComp
        Rectangle {
            visible: root.extraVisible
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius
            color: full.cardColor
            implicitHeight: visible ? extraInner.implicitHeight + Kirigami.Units.mediumSpacing * 2 : 0

            ColumnLayout {
                id: extraInner
                anchors.fill: parent
                anchors.margins: Kirigami.Units.mediumSpacing
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1; font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.2; font.bold: true; opacity: 0.55
                    text: i18n.tr("Extra Usage")
                }
                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents.Label { text: root.formatMoney(root.extraUsedCents) + " / " + root.extraLimitText + " " + i18n.tr("spent") }
                    Item { Layout.fillWidth: true }
                    PlasmaComponents.Label { visible: !root.extraUnlimited; text: Math.round(root.extraPercent) + "%"; font.bold: true; color: root.getUsageColor(root.extraPercent) }
                }
                Rectangle {
                    visible: !root.extraUnlimited
                    Layout.fillWidth: true; Layout.preferredHeight: full.barHeight; radius: full.barHeight / 2
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
                    Rectangle {
                        width: parent.width * Math.min(root.extraPercent / 100, 1); height: parent.height; radius: parent.radius
                        color: root.getUsageColor(root.extraPercent)
                    }
                }
                PlasmaComponents.Label {
                    visible: !root.extraEnabled && root.extraDisabledReason !== ""
                    text: i18n.tr("Disabled:") + " " + root.extraDisabledReason.replace(/_/g, " ")
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.negativeTextColor
                }
            }
        }
    }

    Component {
        id: cardTokensComp
        Rectangle {
            visible: root.hasTokenStats
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius
            color: full.cardColor
            implicitHeight: visible ? tokensInner.implicitHeight + Kirigami.Units.mediumSpacing * 2 : 0

            ColumnLayout {
                id: tokensInner
                anchors.fill: parent
                anchors.margins: Kirigami.Units.mediumSpacing
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents.Label {
                        text: i18n.tr("Today's Tokens")
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1; font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1.2; font.bold: true; opacity: 0.55
                    }
                    PlasmaComponents.Label { text: i18n.tr("local logs"); font.pixelSize: Kirigami.Theme.smallFont.pixelSize; opacity: 0.55 }
                }

                Repeater {
                    model: root.tokenStatsAll
                    delegate: RowLayout {
                        id: tokenRow
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Kirigami.Units.smallSpacing

                        Kirigami.Icon {
                            source: modelData.isOpenCode
                                ? Qt.resolvedUrl("../icons/opencode.svg")
                                : Qt.resolvedUrl("../icons/claude.svg")
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            Layout.alignment: Qt.AlignVCenter
                        }
                        PlasmaComponents.Label {
                            text: modelData.name
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                        }
                        PlasmaComponents.Label {
                            visible: modelData.isOpenCode && modelData.provider !== ""
                                && tokenRow.width >= Kirigami.Units.gridUnit * 18
                            text: modelData.provider
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            opacity: 0.55
                            elide: Text.ElideRight
                            Layout.maximumWidth: Kirigami.Units.gridUnit * 6
                            Layout.minimumWidth: 0
                        }
                        PlasmaComponents.Label {
                            text: root.formatTokens(modelData.output) + " " + i18n.tr("out")
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            opacity: 0.55
                            horizontalAlignment: Text.AlignRight
                        }
                        PlasmaComponents.Label {
                            text: root.formatTokens(modelData.total)
                            font.bold: true
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }
        }
    }

    Component {
        id: cardOpencodeComp
        ColumnLayout {
            spacing: Kirigami.Units.smallSpacing

            // Account and plan, from what the OpenCode CLI reports
            Rectangle {
                Layout.fillWidth: true
                radius: Kirigami.Units.cornerRadius
                color: full.cardColor
                implicitHeight: opencodeAccountInner.implicitHeight + Kirigami.Units.mediumSpacing * 2

                ColumnLayout {
                    id: opencodeAccountInner
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.mediumSpacing
                    spacing: Kirigami.Units.smallSpacing

                    PlasmaComponents.Label {
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1.2; font.bold: true; opacity: 0.55
                        text: i18n.tr("Account")
                    }
                    RowLayout {
                        visible: root.opencode.workspaceName !== ""
                        Layout.fillWidth: true
                        PlasmaComponents.Label { text: i18n.tr("Workspace"); opacity: 0.65 }
                        PlasmaComponents.Label {
                            text: root.opencode.workspaceName
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents.Label { text: i18n.tr("Plan"); opacity: 0.65 }
                        PlasmaComponents.Label {
                            text: "Go"
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }

            Rectangle {
                id: opencodeCard
                Layout.fillWidth: true
                radius: Kirigami.Units.cornerRadius
                color: full.cardColor
                implicitHeight: opencodeInner.implicitHeight + Kirigami.Units.mediumSpacing * 2

                ColumnLayout {
                    id: opencodeInner
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.mediumSpacing
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        Kirigami.Icon {
                            source: (Plasmoid.configuration.panelIcon || "claude") === "tile"
                                ? Qt.resolvedUrl("../icons/opencode-tile.svg")
                                : Qt.resolvedUrl("../icons/opencode.svg")
                            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                        }
                        PlasmaComponents.Label {
                            text: i18n.tr("OpenCode Go")
                            font.bold: true
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                        }
                        PlasmaComponents.Button {
                            visible: root.opencode.usageUrl !== ""
                            text: i18n.tr("Usage page")
                            icon.name: "internet-web-browser"
                            onClicked: Qt.openUrlExternally(root.opencode.usageUrl)
                        }
                    }

                    Repeater {
                        model: root.opencodeMeters

                        delegate: ModelRow {
                            required property var modelData
                            label: modelData.label
                            labelWidth: full.usageLabelWidth
                            percent: root.shown(modelData.percent)
                            barColor: root.getUsageColor(modelData.percent, root.useTimeAware ? modelData.timePct : undefined)
                            barHeight: full.barHeight
                            note: root.opencodeMeterNote(modelData)
                            opacity: root.opencode.isStale ? 0.6 : 1.0
                        }
                    }

                    PlasmaComponents.Label {
                        visible: root.opencode.budgets.length > 0
                        text: i18n.tr("Budgets")
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1.2
                        font.bold: true
                        opacity: 0.55
                    }

                    Repeater {
                        model: root.opencode.budgets

                        delegate: ModelRow {
                            required property var modelData
                            label: root.formatUsd(modelData.spentUsd) + " / " + root.formatUsd(modelData.limitUsd)
                            labelWidth: full.usageLabelWidth
                            percent: modelData.percent
                            barColor: root.getUsageColor(modelData.percent)
                            barHeight: full.barHeight
                            note: root.opencodeMeterNote(modelData)
                            opacity: root.opencode.isStale ? 0.6 : 1.0
                        }
                    }

                    PlasmaComponents.Label {
                        visible: root.opencode.isStale
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        wrapMode: Text.WordWrap
                        text: "⚠ " + (root.opencode.errorMsg !== ""
                            ? root.opencode.errorMsg
                            : i18n.tr("Network error - showing cached data"))
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.neutralTextColor
                    }
                }
            }
        }
    }

    Component {
        id: cardTrendComp
        Rectangle {
            visible: root.hasTrend
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius
            color: full.cardColor
            implicitHeight: visible ? trendInner.implicitHeight + Kirigami.Units.mediumSpacing * 2 : 0

            ColumnLayout {
                id: trendInner
                anchors.fill: parent
                anchors.margins: Kirigami.Units.mediumSpacing
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1; font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1.2; font.bold: true; opacity: 0.55
                        text: i18n.tr("7-day trend")
                    }
                    Repeater {
                        model: root.trendSeries
                        PlasmaComponents.Label {
                            required property var modelData
                            text: "● " + modelData.name
                            color: modelData.color
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        }
                    }
                    PlasmaComponents.Label { text: i18n.tr("weekly usage"); font.pixelSize: Kirigami.Theme.smallFont.pixelSize; opacity: 0.55 }
                }

                TrendChart {
                    Layout.fillWidth: true; Layout.preferredHeight: Kirigami.Units.gridUnit * 2.2
                    series: root.trendSeries
                }
            }
        }
    }

    Component {
        id: cardInstallationsComp
        Rectangle {
            visible: root.installationGroups.length > 0
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius
            color: full.cardColor
            implicitHeight: visible ? installInner.implicitHeight + Kirigami.Units.mediumSpacing * 2 : 0

            ColumnLayout {
                id: installInner
                anchors.fill: parent
                anchors.margins: Kirigami.Units.mediumSpacing
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: root.installationGroups
                    delegate: ColumnLayout {
                        id: installGroup
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        PlasmaComponents.Label {
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1; font.capitalization: Font.AllUppercase
                            font.letterSpacing: 1.2; font.bold: true; opacity: 0.55
                            text: i18n.tr(installGroup.modelData.title)
                        }
                        Repeater {
                            model: installGroup.modelData.rows
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing
                                PlasmaComponents.Label {
                                    text: modelData.name
                                    opacity: 0.65
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    elide: Text.ElideRight
                                }
                                PlasmaComponents.Label { text: modelData.version }
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: cardLinksComp
        Rectangle {
            visible: root.parsedQuickLinks.length > 0
            Layout.fillWidth: true
            radius: Kirigami.Units.cornerRadius
            color: full.cardColor
            implicitHeight: visible ? linksFlow.implicitHeight + Kirigami.Units.mediumSpacing * 2 : 0

            RowLayout {
                id: linksFlow
                anchors.fill: parent
                anchors.margins: Kirigami.Units.mediumSpacing
                spacing: Kirigami.Units.smallSpacing
                Item { Layout.fillWidth: true }

                Repeater {
                    model: root.parsedQuickLinks
                    delegate: Rectangle {
                        radius: Kirigami.Units.cornerRadius
                        color: linkMa.containsMouse
                            ? Qt.alpha(Kirigami.Theme.textColor, 0.15)
                            : Qt.alpha(Kirigami.Theme.textColor, 0.08)
                        implicitWidth: linkRow.implicitWidth + Kirigami.Units.mediumSpacing * 2
                        implicitHeight: linkRow.implicitHeight + Kirigami.Units.smallSpacing * 2

                        RowLayout {
                            id: linkRow
                            anchors.centerIn: parent
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Icon {
                                source: modelData.icon || "internet-web-browser"
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            }
                            PlasmaComponents.Label {
                                text: modelData.name
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            }
                        }
                        MouseArea {
                            id: linkMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.openUrlExternally(modelData.url)
                        }
                    }
                }
                Item { Layout.fillWidth: true }
            }
        }
    }

    // ===== Main layout =====

    ColumnLayout {
        id: mainColumn
        anchors.fill: parent
        anchors.topMargin: Kirigami.Units.smallSpacing
        anchors.bottomMargin: Kirigami.Units.smallSpacing
        anchors.leftMargin: Kirigami.Units.mediumSpacing
        anchors.rightMargin: Kirigami.Units.mediumSpacing
        spacing: Kirigami.Units.smallSpacing

        // ===== Header (always shown) =====
        RowLayout {
            id: headerRow
            visible: root.claudeShown
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                source: (Plasmoid.configuration.panelIcon || "claude") === "tile"
                    ? Qt.resolvedUrl("../icons/claude-tile.svg")
                    : Qt.resolvedUrl("../icons/claude.svg")
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            }

            PlasmaComponents.Label {
                text: i18n.tr("AI Usage")
                font.bold: true
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.25
            }

            ServiceStatusDot {}

            Item { Layout.fillWidth: true }

            Rectangle {
                visible: root.planName !== ""
                Layout.preferredWidth: Math.min(planLabel.implicitWidth + Kirigami.Units.smallSpacing * 2,
                    Kirigami.Units.gridUnit * 10)
                Layout.maximumWidth: Kirigami.Units.gridUnit * 10
                Layout.minimumWidth: 0
                Layout.preferredHeight: planLabel.implicitHeight + Kirigami.Units.smallSpacing
                radius: height / 2
                color: Qt.alpha(full.accent, 0.18)

                PlasmaComponents.Label {
                    id: planLabel
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Kirigami.Units.smallSpacing
                    anchors.rightMargin: Kirigami.Units.smallSpacing
                    text: root.planName
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    font.bold: true; color: full.accent
                }
            }
        }

        // Neutral header when neither provider has usage.
        RowLayout {
            visible: root.noProviderUsage
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                source: Qt.resolvedUrl("../icons/claude-usage-widget.svg")
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            }
            PlasmaComponents.Label {
                text: i18n.tr("AI Usage")
                font.bold: true
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.25
            }
        }

        // ===== Card content =====
        Flickable {
            id: cardFlickable
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.fillHeight: full.scrollable
            Layout.preferredHeight: scrollContent.implicitHeight
            contentWidth: scrollContent.width
            contentHeight: scrollContent.implicitHeight
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds

            PlasmaComponents.ScrollBar.vertical: PlasmaComponents.ScrollBar {
                id: cardScrollBar
                policy: cardFlickable.contentHeight > cardFlickable.height
                    ? PlasmaComponents.ScrollBar.AsNeeded
                    : PlasmaComponents.ScrollBar.AlwaysOff
                leftInset: 0
                rightInset: 0
                rightPadding: 0
            }

            ColumnLayout {
                id: scrollContent
                // The width must not follow the scroll bar's visibility: with
                // wrapping text the narrower content can fit again, the bar
                // hides, the wider content overflows, the bar shows... a layout
                // loop that never ends (100% CPU, the popup stops responding).
                // "Scrollable content" keeps the strip free all the time;
                // otherwise the popup grows with its content, and a bar that
                // shows up on a screen too small for it lies over the edge.
                width: cardFlickable.width - (full.scrollable ? cardScrollBar.width : 0)
                spacing: Kirigami.Units.smallSpacing

                // Neutral message when no provider has usage.
                Rectangle {
                    visible: root.noProviderUsage
                    Layout.fillWidth: true
                    radius: Kirigami.Units.cornerRadius
                    color: full.cardColor
                    implicitHeight: visible ? noProviderInner.implicitHeight + Kirigami.Units.mediumSpacing * 2 : 0

                    ColumnLayout {
                        id: noProviderInner
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.mediumSpacing
                        spacing: Kirigami.Units.smallSpacing

                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            horizontalAlignment: Text.AlignHCenter
                            text: i18n.tr("No provider with usage found. Sign in to Claude Code or OpenCode.")
                        }
                    }
                }

                // ===== Error cards =====
                Rectangle {
                    visible: root.claudeShown && root.errorMsg !== "" && !root.hasTokenError && !root.hasRateLimitError
                    Layout.fillWidth: true
                    radius: Kirigami.Units.cornerRadius
                    color: Qt.alpha(Kirigami.Theme.negativeTextColor, 0.12)
                    implicitHeight: errorColumn.implicitHeight + Kirigami.Units.mediumSpacing * 2

                    ColumnLayout {
                        id: errorColumn
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.mediumSpacing
                        spacing: Kirigami.Units.smallSpacing

                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: "⚠ " + root.errorTitle
                            color: Kirigami.Theme.negativeTextColor
                            font.bold: true
                            wrapMode: Text.WordWrap
                        }
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: root.baseUrl
                                ? i18n.tr("Check base URL and API key in widget settings")
                                : (root.signedOut
                                    ? root.signInHint
                                    : (root.usageUnsafe ? "" : i18n.tr("Will retry automatically")))
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.negativeTextColor
                            wrapMode: Text.WordWrap
                        }
                        PlasmaComponents.Button {
                            visible: root.signedOut && !root.baseUrl && !root.claudeCliMissing
                            text: i18n.tr("Sign in")
                            icon.name: "utilities-terminal"
                            onClicked: root.launchInTerminal("claude auth login")
                        }
                        PlasmaComponents.Button {
                            visible: root.signedOut && root.showCliMissing
                            text: i18n.tr("Install Claude Code")
                            icon.name: "internet-web-browser"
                            onClicked: Qt.openUrlExternally(root.claudeInstallUrl)
                        }
                    }
                }

                // Network error notice (cached data still shown)
                Rectangle {
                    visible: root.claudeShown && root.hasNetworkError
                    Layout.fillWidth: true
                    radius: Kirigami.Units.cornerRadius
                    color: Qt.alpha(Kirigami.Theme.neutralTextColor, 0.12)
                    implicitHeight: cardNetErrorLabel.implicitHeight + Kirigami.Units.mediumSpacing * 2

                    PlasmaComponents.Label {
                        id: cardNetErrorLabel
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.mediumSpacing
                        text: "⚠ " + i18n.tr("Network error - showing cached data")
                        color: Kirigami.Theme.neutralTextColor
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        wrapMode: Text.WordWrap
                    }
                }

                Rectangle {
                    visible: root.claudeShown && root.hasTokenError
                    Layout.fillWidth: true
                    radius: Kirigami.Units.cornerRadius
                    color: Qt.alpha(Kirigami.Theme.negativeTextColor, 0.12)
                    implicitHeight: tokenErrorColumn.implicitHeight + Kirigami.Units.mediumSpacing * 2

                    ColumnLayout {
                        id: tokenErrorColumn
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.mediumSpacing
                        spacing: Kirigami.Units.smallSpacing

                        PlasmaComponents.Label {
                            text: "⚠ " + i18n.tr("Re-login required")
                            color: Kirigami.Theme.negativeTextColor
                            font.bold: true
                        }

                        PlasmaComponents.Button {
                            visible: !root.claudeCliMissing
                            text: i18n.tr("Open Claude")
                            icon.name: "utilities-terminal"
                            onClicked: root.launchInTerminal("claude")
                        }
                        PlasmaComponents.Button {
                            visible: root.claudeCliMissing
                            text: i18n.tr("Install Claude Code")
                            icon.name: "internet-web-browser"
                            onClicked: Qt.openUrlExternally(root.claudeInstallUrl)
                        }
                    }
                }

                Rectangle {
                    visible: root.claudeShown && root.hasRateLimitError
                    Layout.fillWidth: true
                    radius: Kirigami.Units.cornerRadius
                    color: Qt.alpha(Kirigami.Theme.negativeTextColor, 0.12)
                    implicitHeight: rateLimitColumn.implicitHeight + Kirigami.Units.mediumSpacing * 2

                    ColumnLayout {
                        id: rateLimitColumn
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.mediumSpacing
                        spacing: Kirigami.Units.smallSpacing

                        PlasmaComponents.Label {
                            text: "⚠ " + i18n.tr("Rate limited")
                            color: Kirigami.Theme.negativeTextColor
                            font.bold: true
                        }
                        PlasmaComponents.Label {
                            text: i18n.tr("Auto-retry in") + " " + Math.round(root.rateLimitBackoffMs / 60000) + " min"
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.negativeTextColor
                        }
                    }
                }

                ServiceStatusCard {}

                // ===== Dynamic cards from cardOrder =====
                Repeater {
                    id: cardsRepeater
                    model: full.cardOrder

                    Item {
                        id: cardWrapper
                        required property var modelData
                        required property int index
                        // These can hold OpenCode data when Claude is hidden.
                        readonly property bool cardAllowed: ["tokens", "opencode", "trend", "installations"]
                            .indexOf(modelData.id) >= 0 || root.claudeShown

                        Layout.fillWidth: true
                        implicitHeight: cardContent.item ? cardContent.item.implicitHeight : 0
                        visible: cardAllowed && modelData.enabled !== false && full.isCardContentVisible(modelData.id)

                        Loader {
                            id: cardContent
                            active: cardWrapper.cardAllowed && cardWrapper.modelData.enabled !== false
                            anchors.left: parent.left
                            anchors.right: parent.right
                            sourceComponent: full.cardComponents[cardWrapper.modelData.id] || null
                        }
                    }
                }

                // Refresh-interval warning
                PlasmaComponents.Label {
                    visible: root.claudeShown && (Plasmoid.configuration.refreshInterval || 5) < 5
                    text: "⚠ " + i18n.tr("Values under 5 min may cause rate limiting")
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.neutralTextColor
                    font.italic: true
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    wrapMode: Text.WordWrap
                }

                // ===== Footer =====
                ColumnLayout {
                    id: footerCol
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Kirigami.Units.smallSpacing

                    // Each update pill gets its own line so two pills can never
                    // squeeze the status/Refresh row or overlap the status text.
                    RowLayout {
                        visible: root.claudeShown && root.updateAvailable
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0

                        Rectangle {
                            Layout.preferredWidth: Math.min(updateLabel.implicitWidth + Kirigami.Units.largeSpacing,
                                footerCol.width)
                            Layout.maximumWidth: footerCol.width
                            Layout.preferredHeight: updateLabel.implicitHeight + Kirigami.Units.smallSpacing
                            radius: height / 2
                            color: Qt.alpha(full.accent, 0.18)

                            PlasmaComponents.Label {
                                id: updateLabel
                                anchors.centerIn: parent
                                text: "⬆ Claude Code " + root.latestVersion + " " + i18n.tr("available")
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                font.bold: true; color: full.accent
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.launchInTerminal("claude update")
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    // Widget update: green pill, opens the fork's GitHub page
                    RowLayout {
                        visible: root.widgetUpdateAvailable
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0

                        Rectangle {
                            Layout.preferredWidth: Math.min(widgetUpdateLabel.implicitWidth + Kirigami.Units.largeSpacing,
                                footerCol.width)
                            Layout.maximumWidth: footerCol.width
                            Layout.preferredHeight: widgetUpdateLabel.implicitHeight + Kirigami.Units.smallSpacing
                            radius: height / 2
                            color: Qt.alpha(Kirigami.Theme.positiveTextColor, widgetUpdateMouse.containsMouse ? 0.3 : 0.18)

                            PlasmaComponents.Label {
                                id: widgetUpdateLabel
                                anchors.centerIn: parent
                                text: "⬆ " + i18n.tr("Widget update") + " " + root.widgetLatestVersion
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                font.bold: true
                                color: Kirigami.Theme.positiveTextColor
                            }

                            MouseArea {
                                id: widgetUpdateMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openWidgetUpdates()
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Kirigami.Units.smallSpacing

                        // fillWidth + minimumWidth 0 so the status text can elide
                        // instead of overflowing or overlapping the Refresh button.
                        PlasmaComponents.Label {
                            text: full.statusText
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            opacity: 0.65; elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                        }

                        PlasmaComponents.ToolButton {
                            visible: root.canReloadSession
                            enabled: !root.reloadSessionDisabled
                            icon.name: "user-identity"
                            text: i18n.tr("Reload session")
                            display: QQC2.AbstractButton.IconOnly
                            Layout.fillWidth: false
                            Layout.minimumWidth: implicitWidth
                            onClicked: root.reloadSession()
                            QQC2.ToolTip.visible: hovered
                            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            QQC2.ToolTip.text: i18n.tr("Reload session") + ": "
                                + i18n.tr("Signs in to Claude Code again to refresh the plan and session.")
                        }
                        PlasmaComponents.ToolButton {
                            icon.name: "view-refresh"
                            text: i18n.tr("Refresh")
                            Layout.fillWidth: false
                            Layout.minimumWidth: implicitWidth
                            onClicked: root.refresh()
                        }
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
    }

}
