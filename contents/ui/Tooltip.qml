/*
    SPDX-FileCopyrightText: 2025 izll
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

Item {
    id: tooltip

    implicitWidth: content.implicitWidth + Kirigami.Units.gridUnit
    implicitHeight: content.implicitHeight + Kirigami.Units.gridUnit

    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.inherit: false

    // Long messages wrap instead of stretching the tooltip across the screen.
    readonly property int maxTextWidth: Kirigami.Units.gridUnit * 24

    // Provider header names are one point bigger than the default tooltip
    // subText (system/default font, normal weight, opacity 0.6).
    readonly property int providerPointSize: Kirigami.Theme.defaultFont.pointSize + 1
    FontMetrics {
        id: providerFontMetrics
        font.pointSize: tooltip.providerPointSize
    }
    readonly property int headerIconSize: Math.ceil(providerFontMetrics.height)

    readonly property string claudeIcon: Qt.resolvedUrl((Plasmoid.configuration.panelIcon || "claude") === "tile"
        ? "../icons/claude-tile.svg" : "../icons/claude.svg").toString()
    readonly property string opencodeIcon: Qt.resolvedUrl((Plasmoid.configuration.panelIcon || "claude") === "tile"
        ? "../icons/opencode-tile.svg" : "../icons/opencode.svg").toString()

    readonly property string claudeErrorText: root.signedOut && !root.baseUrl
        ? root.errorTitle + " - " + root.signInHint : root.errorMsg

    readonly property bool showLoading: !root.noProviderUsage && !root.claudeShown && !root.opencodeHasUsage
        && (root.claudePending || root.opencodePending)

    function remainingText(resetTime) {
        void(root.nowTick)
        return root.formatTimeRemaining(resetTime)
    }

    function quotaResetNoteFromRemaining(remaining) {
        if (!remaining)
            return ""
        return " (" + remaining + " " + i18n.tr("until quota reset") + ")"
    }

    function quotaResetNote(resetTime) {
        return quotaResetNoteFromRemaining(remainingText(resetTime))
    }

    // Same rule as root.limitResetNote(): model limits only show their own
    // reset when it differs from the weekly reset.
    function modelResetNote(entry) {
        return quotaResetNoteFromRemaining(root.limitResetNote(entry))
    }

    function opencodeMeterLabel(id) {
        if (id === "rolling") return i18n.tr("5h")
        if (id === "weekly") return i18n.tr("Weekly")
        return i18n.tr("Monthly")
    }

    // Matches DefaultToolTip.qml's subText: PlasmaComponents.Label with the
    // default font, normal weight, theme text colour and opacity 0.6.
    component SubLabel: PlasmaComponents.Label {
        color: Kirigami.Theme.textColor
        opacity: 0.6
        textFormat: Text.PlainText
    }

    // Provider section header name: full-opacity theme text, bold, subText + 1 pt.
    component ProviderLabel: PlasmaComponents.Label {
        color: Kirigami.Theme.textColor
        opacity: 1.0
        font.bold: true
        font.pointSize: tooltip.providerPointSize
        textFormat: Text.PlainText
    }

    component MetricLine: RowLayout {
        id: line

        property string labelText: ""
        property string valueText: ""
        property color valueColor: Kirigami.Theme.textColor
        property string suffixText: ""
        property string noteText: ""

        spacing: 0
        Layout.maximumWidth: tooltip.maxTextWidth
        Layout.preferredWidth: Math.min(implicitWidth, tooltip.maxTextWidth)

        SubLabel { text: line.labelText }
        SubLabel { text: line.valueText; color: line.valueColor }
        SubLabel { visible: line.suffixText.length > 0; text: line.suffixText }
        SubLabel {
            visible: line.noteText.length > 0
            text: line.noteText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }

    ColumnLayout {
        id: content

        anchors {
            left: parent.left
            top: parent.top
            margins: Kirigami.Units.largeSpacing
        }
        spacing: Kirigami.Units.smallSpacing

        // Title styled like DefaultToolTip.qml's mainText (Kirigami.Heading level 3)
        Kirigami.Heading {
            level: 3
            Layout.fillWidth: true
            elide: Text.ElideRight
            wrapMode: Text.Wrap
            text: i18n.tr("AI Usage")
            textFormat: Text.PlainText
            visible: text !== ""
        }

        SubLabel {
            visible: root.noProviderUsage
            text: i18n.tr("No provider with usage found. Sign in to Claude Code or OpenCode.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: tooltip.maxTextWidth
            Layout.preferredWidth: Math.min(implicitWidth, tooltip.maxTextWidth)
        }

        SubLabel {
            visible: tooltip.showLoading
            text: i18n.tr("Loading...")
        }

        // Claude Code section
        ColumnLayout {
            visible: !root.noProviderUsage && root.claudeShown
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                spacing: Kirigami.Units.smallSpacing

                Image {
                    source: tooltip.claudeIcon
                    sourceSize: Qt.size(tooltip.headerIconSize * Screen.devicePixelRatio,
                                        tooltip.headerIconSize * Screen.devicePixelRatio)
                    Layout.preferredWidth: tooltip.headerIconSize
                    Layout.preferredHeight: tooltip.headerIconSize
                    Layout.alignment: Qt.AlignVCenter
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }
                ProviderLabel {
                    text: i18n.tr("Claude Code")
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            SubLabel {
                visible: root.claudeReLoginOnly
                text: i18n.tr("Re-login required")
            }

            SubLabel {
                visible: !root.claudeReLoginOnly && !root.metricsVisible && tooltip.claudeErrorText !== ""
                text: tooltip.claudeErrorText
                wrapMode: Text.Wrap
                Layout.maximumWidth: tooltip.maxTextWidth
                Layout.preferredWidth: Math.min(implicitWidth, tooltip.maxTextWidth)
            }

            ColumnLayout {
                visible: !root.claudeReLoginOnly && root.metricsVisible
                spacing: Kirigami.Units.smallSpacing

                MetricLine {
                    visible: Plasmoid.configuration.showSession !== false
                    labelText: i18n.tr("Session (5hr)") + ": "
                    valueText: Math.round(root.shown(root.sessionUsagePercent)) + "%"
                    valueColor: root.getUsageColor(root.sessionUsagePercent,
                        root.useTimeAware ? root.sessionTimePct : undefined, root.sessionSeverity)
                    suffixText: root.percentSuffix
                    noteText: tooltip.quotaResetNote(root.sessionResetTime)
                }

                MetricLine {
                    visible: Plasmoid.configuration.showWeekly !== false
                    labelText: i18n.tr("Weekly (7day)") + ": "
                    valueText: Math.round(root.shown(root.weeklyUsagePercent)) + "%"
                    valueColor: root.getUsageColor(root.weeklyUsagePercent,
                        root.useTimeAware ? root.weeklyTimePct : undefined, root.weeklySeverity)
                    suffixText: root.percentSuffix
                    noteText: tooltip.quotaResetNote(root.weeklyResetTime)
                }

                Repeater {
                    model: root.modelLimits

                    delegate: MetricLine {
                        required property var modelData

                        visible: root.isModelShownInPanel(modelData.label)
                        labelText: modelData.label + ": "
                        valueText: Math.round(root.shown(modelData.percent)) + "%"
                        valueColor: root.getUsageColor(modelData.percent,
                            root.useTimeAware ? root.weeklyTimePct : undefined, modelData.severity)
                        suffixText: root.percentSuffix
                        noteText: tooltip.modelResetNote(modelData)
                    }
                }

                MetricLine {
                    visible: root.dailyTarget !== null
                    labelText: i18n.tr("Today") + ": "
                    valueText: root.dailyTargetText
                    valueColor: root.dailyTargetColor
                    suffixText: root.dailyTargetIdle ? "" : root.percentSuffix
                    noteText: root.dailyTarget && root.dailyTarget.since !== null
                        ? " (" + i18n.tr("Counted from:") + " " + Qt.formatTime(new Date(root.dailyTarget.since), "hh:mm") + ")"
                        : ""
                }

                Repeater {
                    model: root.serviceProblem ? root.serviceIssues : []

                    delegate: SubLabel {
                        required property var modelData

                        text: "⚠ " + modelData.name + ": " + root.serviceStatusText(modelData.status)
                        wrapMode: Text.Wrap
                        Layout.maximumWidth: tooltip.maxTextWidth
                        Layout.preferredWidth: Math.min(implicitWidth, tooltip.maxTextWidth)
                    }
                }
            }
        }

        Kirigami.Separator {
            visible: !root.noProviderUsage && root.claudeShown && root.opencodeHasUsage
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }

        // OpenCode section
        ColumnLayout {
            visible: !root.noProviderUsage && root.opencodeHasUsage
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                spacing: Kirigami.Units.smallSpacing

                Image {
                    source: tooltip.opencodeIcon
                    sourceSize: Qt.size(tooltip.headerIconSize * Screen.devicePixelRatio,
                                        tooltip.headerIconSize * Screen.devicePixelRatio)
                    Layout.preferredWidth: tooltip.headerIconSize
                    Layout.preferredHeight: tooltip.headerIconSize
                    Layout.alignment: Qt.AlignVCenter
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }
                ProviderLabel {
                    text: i18n.tr("OpenCode")
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            Repeater {
                model: root.opencodeMeters

                delegate: MetricLine {
                    required property var modelData

                    labelText: tooltip.opencodeMeterLabel(modelData.id) + ": "
                    valueText: Math.round(root.shown(modelData.percent)) + "%"
                    valueColor: root.getUsageColor(modelData.percent,
                        root.useTimeAware ? modelData.timePct : undefined)
                    suffixText: root.percentSuffix
                    noteText: modelData.resetsAt > 0
                        ? tooltip.quotaResetNote(new Date(modelData.resetsAt)) : ""
                }
            }

            SubLabel {
                visible: root.opencodeMeters.length === 0
                text: root.opencode.budgets.length > 0
                    ? i18n.tr("OpenCode Go") + ": " + root.formatUsd(root.opencode.budgets[0].spentUsd)
                        + " / " + root.formatUsd(root.opencode.budgets[0].limitUsd)
                    : i18n.tr("OpenCode Go")
            }
        }
    }
}
