import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

Item {
    id: compact

    // Cap the metrics at the panel's thickness, which the panel fixes: the
    // height in a horizontal panel, the width in a vertical one. When the
    // widget's own layout stacks its metrics along the thick axis, each one
    // gets half of it. Only the real panel orientation (formFactor) matters
    // here -- the widget's layout setting says nothing about the panel. The
    // desktop is not capped.
    readonly property bool inHorizontalPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
    readonly property bool inVerticalPanel: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property int availableHeight: {
        if (inHorizontalPanel && compact.height > 0)
            return Math.max(12, root.isVerticalLayout ? Math.floor(compact.height / 2) - 2 : compact.height)
        if (inVerticalPanel && compact.width > 0)
            return Math.max(12, root.isVerticalLayout ? compact.width - 4 : Math.floor(compact.width / 2) - 2)
        return -1
    }

    readonly property int panelMargin: Plasmoid.configuration.panelMargin !== undefined ? Plasmoid.configuration.panelMargin : 4

    // Whether a model limit before index i is shown in the panel, so a meter
    // gets its leading gap only when something comes before it
    function modelShownBefore(i) {
        for (var j = 0; j < i && j < root.modelLimits.length; j++) {
            if (root.isModelShownInPanel(root.modelLimits[j].label))
                return true
        }
        return false
    }

    // Session, Weekly or a model limit is shown before the Today meter
    readonly property bool meterShownBeforeToday: Plasmoid.configuration.showSession !== false
        || Plasmoid.configuration.showWeekly !== false || compact.modelShownBefore(root.modelLimits.length)

    function fitted(size) {
        return compact.availableHeight < 0 ? size : Math.min(size, compact.availableHeight)
    }


    // Size and Spacing presets (Panel tab); "large" is the default. Size only
    // changes heights (icon, gauges, numbers), never the gauge widths.
    readonly property string sizePreset: Plasmoid.configuration.panelSize || "large"
    readonly property real sizeScale: sizePreset === "small" ? 0.64 : sizePreset === "medium" ? 0.82 : 1
    // Numbers, rings and dots shrink less, or they become unreadable
    readonly property real textScale: sizePreset === "small" ? 0.76 : sizePreset === "medium" ? 0.88 : 1
    readonly property string spacingPreset: Plasmoid.configuration.panelSpacing || "large"
    readonly property real spacingScale: spacingPreset === "small" ? 0.5 : spacingPreset === "medium" ? 0.75 : 1
    // Between neighbouring items and, added to two itemGaps, between providers
    readonly property int itemGap: Math.round(Kirigami.Units.smallSpacing * spacingScale)
    readonly property int providerGap: Math.round(Kirigami.Units.smallSpacing
        * (spacingPreset === "small" ? 0.25 : spacingPreset === "medium" ? 0.5 : 1))

    // An explicitly set icon size is not scaled -- the settings page shows it
    // in pixels, so scaling it would make that label a lie -- but, like every
    // metric, it is capped at the panel thickness so it can't be clipped.
    // "Auto" means "pick something sensible", and the metrics scale is part of that.
    readonly property int effectiveIconSize: Math.round(fitted(Plasmoid.configuration.iconSize > 0
        ? Plasmoid.configuration.iconSize
        : Math.round(Kirigami.Units.iconSizes.smallMedium * root.metricsScale)) * compact.sizeScale)

    // OpenCode group helpers (second provider)
    readonly property bool ocRolling: root.opencode.hasRolling
        && Plasmoid.configuration.opencodeShowRolling !== false
    readonly property bool ocWeekly: root.opencode.hasWeekly
        && Plasmoid.configuration.opencodeShowWeekly !== false
    readonly property bool ocMonthly: root.opencode.hasMonthly
        && Plasmoid.configuration.opencodeShowMonthly !== false
    readonly property real ocOpacity: root.opencode.isStale ? 0.6 : 1.0
    readonly property string ocIcon: Qt.resolvedUrl((Plasmoid.configuration.panelIcon || "claude") === "tile"
        ? "../icons/opencode-tile.svg" : "../icons/opencode.svg").toString()

    // Primary-provider-only mode: when enabled, show the selected primary
    // provider in the panel and reveal the others on hover (also kept visible
    // while the popup is expanded). If the selected primary has nothing to
    // show, the other provider stays visible instead of leaving the panel empty.
    readonly property bool primaryProviderOnly: Plasmoid.configuration.primaryProviderOnly === true
    readonly property bool primaryIsClaude: (Plasmoid.configuration.primaryProvider || "claude") !== "opencode"
    readonly property bool claudePanelContent: (root.claudeIconShown && Plasmoid.configuration.showIcon !== false)
        || (root.claudeShown && root.showUsageStats)
    readonly property bool opencodePanelContent: (root.opencodeIconShown && Plasmoid.configuration.showIcon !== false)
        || root.opencodeUsageShown
    readonly property bool hideOpencodeForPrimary: primaryProviderOnly && primaryIsClaude && claudePanelContent
    readonly property bool hideClaudeForPrimary: primaryProviderOnly && !primaryIsClaude && opencodePanelContent
    // Hover state and 300 ms leave delay (hysteresis while the width changes).
    property bool hoverRevealed: false
    readonly property bool secondaryRevealed: compact.hoverRevealed || root.expanded
    readonly property bool claudeAllowed: !compact.hideClaudeForPrimary || compact.secondaryRevealed
    readonly property bool opencodeAllowed: !compact.hideOpencodeForPrimary || compact.secondaryRevealed

    readonly property int ringSize: Math.round(fitted(Math.round(28 * root.metricsScale)) * compact.textScale)
    // Derived from the ring's real size, not from the scale, so a panel-capped
    // ring keeps a stroke that fits it. The stroke grows more slowly than the
    // ring: scaling it proportionally keeps the ring looking like a magnified
    // version of the small one, while a larger ring with a relatively finer
    // stroke is what reads as elegant.
    readonly property int ringLineWidth: Math.max(2, Math.round(3 + (compact.ringSize - 28) * 0.06))
    // The number inside a ring takes a slightly larger share as the widget
    // grows: at a bigger size there is room for it, and a panel-capped ring
    // would otherwise keep a number sized for a 28px ring. 100% stays at 0.3.
    readonly property real ringFontScale: Math.min(0.36, 0.3 + (root.metricsScale - 1) * 0.04)

    readonly property real ringLogoScale: Math.max(50, Math.min(Plasmoid.configuration.ringLogoSize || 85, 100)) / 100
    readonly property int barWidth: Math.round(32 * root.metricsScale)
    // As tall as the icon. Never size a gauge from its parent's height: in a
    // vertical layout that height comes from usageRow's implicit height, and
    // the layout never settles (plasmashell hangs at 100% CPU, #26).
    readonly property int barHeight: compact.effectiveIconSize
    // Capped against the bar's own height: a number taller than roughly half
    // the bar fills it edge to edge, and centring the font's bounding box then
    // reads as the digits sitting too high, since digits have no descenders.
    readonly property int barFontSize: Math.round((compact.availableHeight < 0
        ? Math.round(9 * root.metricsScale)
        : Math.min(Math.round(9 * root.metricsScale), Math.round(compact.availableHeight * 0.5))) * compact.textScale)
    readonly property int dotSize: Math.round(fitted(Math.round(10 * root.metricsScale)) * compact.textScale)
    // In a vertical panel the gauge sits above its number and must fit the
    // panel's width: five segments and four gaps take about 8 segment widths.
    // The budget comes from the panel thickness, never from the content.
    readonly property int segmentWidth: compact.inVerticalPanel && compact.availableHeight > 0
        ? Math.max(2, Math.min(Math.round(4 * root.metricsScale),
                               Math.floor((compact.availableHeight - 2 * compact.panelMargin) / 8)))
        : Math.max(3, Math.round(4 * root.metricsScale))
    // The "1d" that marks the Today meter in the Text, Bar and Segments styles
    readonly property int todayLabelSize: Math.max(7, Math.round(compact.textFontSize * 0.75))
    readonly property int segmentHeight: compact.effectiveIconSize
    readonly property int segmentGap: compact.spacingPreset === "large"
        ? Math.max(1, Math.round(compact.segmentWidth / 2)) : 1
    readonly property int numberGap: Math.max(2, Math.round(Math.max(3, compact.segmentWidth) * compact.spacingScale))
    // Capped so the text fits the panel thickness (text line height is ~1.4x the pixel size).
    readonly property int textFontSize: Math.round((compact.availableHeight < 0
        ? Math.round(Kirigami.Theme.defaultFont.pixelSize * root.metricsScale)
        : Math.min(Math.round(Kirigami.Theme.defaultFont.pixelSize * root.metricsScale),
                   Math.max(Kirigami.Theme.defaultFont.pixelSize, Math.floor(compact.availableHeight / 1.4)))) * compact.textScale)

    Layout.minimumWidth: usageRow.implicitWidth + (Plasmoid.configuration.panelMargin !== undefined ? Plasmoid.configuration.panelMargin : 4) * 2
    Layout.minimumHeight: root.isVerticalLayout ? usageRow.implicitHeight + (Plasmoid.configuration.panelMargin !== undefined ? Plasmoid.configuration.panelMargin : 4) * 2 : Kirigami.Units.iconSizes.medium
    Layout.preferredWidth: usageRow.implicitWidth + (Plasmoid.configuration.panelMargin !== undefined ? Plasmoid.configuration.panelMargin : 4) * 2
    Layout.preferredHeight: root.isVerticalLayout ? usageRow.implicitHeight + (Plasmoid.configuration.panelMargin !== undefined ? Plasmoid.configuration.panelMargin : 4) * 2 : -1

    MouseArea {
        id: panelMouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        onContainsMouseChanged: {
            if (containsMouse) {
                hoverLeaveTimer.stop()
                compact.hoverRevealed = true
            } else if (!root.expanded) {
                hoverLeaveTimer.restart()
            }
        }
    }

    Timer {
        id: hoverLeaveTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!panelMouse.containsMouse && !root.expanded)
                compact.hoverRevealed = false
        }
    }

    Connections {
        target: root
        function onExpandedChanged() {
            if (root.expanded) {
                hoverLeaveTimer.stop()
            } else if (!panelMouse.containsMouse) {
                hoverLeaveTimer.restart()
            }
        }
    }

    GridLayout {
        id: usageRow
        anchors.centerIn: parent
        columns: root.isVerticalLayout ? 1 : -1
        rows: root.isVerticalLayout ? -1 : 1
        flow: root.isVerticalLayout ? GridLayout.TopToBottom : GridLayout.LeftToRight
        columnSpacing: compact.itemGap
        rowSpacing: Math.round(compact.itemGap / 2)

        // Generic widget icon whenever no provider draws anything in the panel
        Item {
            visible: root.noPanelProvider
            Layout.preferredWidth: compact.effectiveIconSize
            Layout.preferredHeight: compact.effectiveIconSize

            Image {
                anchors.fill: parent
                source: Qt.resolvedUrl("../icons/claude-usage-widget.svg")
                sourceSize: Qt.size(parent.width * Screen.devicePixelRatio, parent.height * Screen.devicePixelRatio)
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
        }

        // Claude icon with error/update indicator
        Item {
            visible: root.claudeIconShown && compact.claudeAllowed && Plasmoid.configuration.showIcon !== false
            Layout.preferredWidth: compact.effectiveIconSize
            Layout.preferredHeight: compact.effectiveIconSize
            Layout.rightMargin: compact.itemGap

            Image {
                anchors.fill: parent
                source: (Plasmoid.configuration.panelIcon || "claude") === "tile"
                    ? Qt.resolvedUrl("../icons/claude-tile.svg")
                    : Qt.resolvedUrl("../icons/claude.svg")
                sourceSize: Qt.size(parent.width * Screen.devicePixelRatio, parent.height * Screen.devicePixelRatio)
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            Rectangle {
                visible: root.hasTokenError || root.hasRateLimitError || root.hasNetworkError || root.serviceProblem || root.updateAvailable
                width: Math.max(8, Math.round(compact.effectiveIconSize / 3))
                height: width
                radius: width / 2
                color: (root.hasTokenError || root.hasRateLimitError || root.hasNetworkError || root.serviceProblem)
                    ? Kirigami.Theme.negativeTextColor
                    : "#D97757"
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: -2
                anchors.bottomMargin: -2
            }
        }

        // Error state (non-token errors)
        PlasmaComponents.Label {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.errorMsg !== "" && !root.hasTokenError && !root.hasRateLimitError
            text: "⚠"
            font.pixelSize: Kirigami.Theme.defaultFont.pixelSize
            color: Kirigami.Theme.negativeTextColor
        }

        // Re-login required without cached usage: icon + error only, no 0% meters.
        PlasmaComponents.Label {
            visible: root.claudeReLoginOnly && compact.claudeAllowed && root.showUsageStats
            text: "⚠ " + i18n.tr("Re-login required")
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: Kirigami.Theme.negativeTextColor
        }

        // === TEXT STYLE ===

        Rectangle {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "text" && (Plasmoid.configuration.showSession !== false) && root.metricsVisible
            Layout.preferredWidth: compact.dotSize
            Layout.preferredHeight: compact.dotSize
            radius: compact.dotSize / 2
            color: root.getUsageColor(root.sessionUsagePercent, root.useTimeAware ? root.sessionTimePct : undefined, root.sessionSeverity)
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
        }

        PlasmaComponents.Label {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "text" && (Plasmoid.configuration.showSession !== false) && root.metricsVisible
            text: Math.round(root.shown(root.sessionUsagePercent)) + "%"
            font.pixelSize: compact.textFontSize
            font.bold: true
            color: root.useTimeAware ? root.getUsageColor(root.sessionUsagePercent, root.sessionTimePct, root.sessionSeverity) : Kirigami.Theme.textColor
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
        }

        PlasmaComponents.Label {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && !root.isVerticalLayout && root.effectivePanelStyle === "text" && (Plasmoid.configuration.showSession !== false) && (Plasmoid.configuration.showWeekly !== false) && root.metricsVisible
            text: "|"
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.25 : root.isStale ? 0.35 : 0.5
            font.pixelSize: compact.textFontSize
        }

        Rectangle {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "text" && (Plasmoid.configuration.showWeekly !== false) && root.metricsVisible
            Layout.preferredWidth: compact.dotSize
            Layout.preferredHeight: compact.dotSize
            radius: compact.dotSize / 2
            color: root.getUsageColor(root.weeklyUsagePercent, root.useTimeAware ? root.weeklyTimePct : undefined, root.weeklySeverity)
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
        }

        PlasmaComponents.Label {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "text" && (Plasmoid.configuration.showWeekly !== false) && root.metricsVisible
            text: Math.round(root.shown(root.weeklyUsagePercent)) + "%"
            font.pixelSize: compact.textFontSize
            font.bold: true
            color: root.useTimeAware ? root.getUsageColor(root.weeklyUsagePercent, root.weeklyTimePct, root.weeklySeverity) : Kirigami.Theme.textColor
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
        }

        Repeater {
            model: root.modelLimits
            delegate: Row {
                visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "text" && root.isModelShownInPanel(modelData.label) && root.metricsVisible
                spacing: compact.itemGap

                PlasmaComponents.Label {
                    visible: !root.isVerticalLayout && ((Plasmoid.configuration.showSession !== false) || (Plasmoid.configuration.showWeekly !== false))
                    text: "|"
                    opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.25 : root.isStale ? 0.35 : 0.5
                    font.pixelSize: compact.textFontSize
                }

                Rectangle {
                    width: compact.dotSize; height: compact.dotSize; radius: compact.dotSize / 2
                    color: root.getUsageColor(modelData.percent, root.useTimeAware ? root.weeklyTimePct : undefined, modelData.severity)
                    opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
                    anchors.verticalCenter: parent.verticalCenter
                }

                PlasmaComponents.Label {
                    text: Math.round(root.shown(modelData.percent)) + "%"
                    font.pixelSize: compact.textFontSize
                    font.bold: true
                    color: root.useTimeAware ? root.getUsageColor(modelData.percent, root.weeklyTimePct, modelData.severity) : Kirigami.Theme.textColor
                    opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
                }
            }
        }

        // In the vertical layout the label sits above the number, as Session's
        // and Weekly's dots do, so the meter keeps to a vertical panel's width
        Grid {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "text" && root.dailyTarget !== null && root.metricsVisible
            columns: root.isVerticalLayout ? 1 : 3
            columnSpacing: compact.itemGap
            rowSpacing: Math.round(compact.itemGap / 2)
            verticalItemAlignment: Grid.AlignVCenter

            PlasmaComponents.Label {
                visible: !root.isVerticalLayout && compact.meterShownBeforeToday
                text: "|"
                opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.25 : root.isStale ? 0.35 : 0.5
                font.pixelSize: compact.textFontSize
            }

            // A coloured "1d" in place of the dot, or it reads as a model limit
            PlasmaComponents.Label {
                text: "1d"
                font.pixelSize: compact.todayLabelSize
                font.bold: true
                color: root.dailyTargetColor
                opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
            }

            PlasmaComponents.Label {
                text: root.dailyTargetText
                font.pixelSize: compact.textFontSize
                font.bold: true
                color: root.useTimeAware ? root.dailyTargetColor : Kirigami.Theme.textColor
                opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
            }
        }

        // === BAR STYLE ===

        Item {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "bar" && (Plasmoid.configuration.showSession !== false) && root.metricsVisible
            Layout.preferredWidth: compact.barWidth
            Layout.preferredHeight: compact.barHeight
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Kirigami.Theme.backgroundColor
                border.color: Kirigami.Theme.disabledTextColor
                border.width: 1

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    height: Math.max((parent.height - 2) * Math.min(root.shown(root.sessionUsagePercent) / 100, 1), 1)
                    radius: 2
                    color: root.getUsageColor(root.sessionUsagePercent, root.useTimeAware ? root.sessionTimePct : undefined, root.sessionSeverity)
                }

                Rectangle {
                    visible: root.useTimeAware && root.sessionTimePct >= 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    y: parent.height - 1 - (parent.height - 2) * Math.min(Math.max(root.shownTime(root.sessionTimePct), 0), 100) / 100
                    height: 2
                    color: Kirigami.Theme.textColor
                    opacity: 0.6
                }
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: Math.round(root.shown(root.sessionUsagePercent))
                font.pixelSize: compact.barFontSize
                font.bold: true
                color: Kirigami.Theme.textColor
                style: Text.Outline
                styleColor: Kirigami.Theme.backgroundColor
            }
        }

        Item {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "bar" && (Plasmoid.configuration.showWeekly !== false) && root.metricsVisible
            Layout.preferredWidth: compact.barWidth
            Layout.preferredHeight: compact.barHeight
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Kirigami.Theme.backgroundColor
                border.color: Kirigami.Theme.disabledTextColor
                border.width: 1

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    height: Math.max((parent.height - 2) * Math.min(root.shown(root.weeklyUsagePercent) / 100, 1), 1)
                    radius: 2
                    color: root.getUsageColor(root.weeklyUsagePercent, root.useTimeAware ? root.weeklyTimePct : undefined, root.weeklySeverity)
                }

                Rectangle {
                    visible: root.useTimeAware && root.weeklyTimePct >= 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    y: parent.height - 1 - (parent.height - 2) * Math.min(Math.max(root.shownTime(root.weeklyTimePct), 0), 100) / 100
                    height: 2
                    color: Kirigami.Theme.textColor
                    opacity: 0.6
                }
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: Math.round(root.shown(root.weeklyUsagePercent))
                font.pixelSize: compact.barFontSize
                font.bold: true
                color: Kirigami.Theme.textColor
                style: Text.Outline
                styleColor: Kirigami.Theme.backgroundColor
            }
        }

        Repeater {
            model: root.modelLimits
            delegate: Item {
                visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "bar" && root.isModelShownInPanel(modelData.label) && root.metricsVisible
                Layout.preferredWidth: compact.barWidth
                Layout.preferredHeight: compact.barHeight
                opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0

                Rectangle {
                    anchors.fill: parent
                    radius: 3
                    color: Kirigami.Theme.backgroundColor
                    border.color: Kirigami.Theme.disabledTextColor
                    border.width: 1

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 1
                        height: Math.max((parent.height - 2) * Math.min(root.shown(modelData.percent) / 100, 1), 1)
                        radius: 2
                        color: root.getUsageColor(modelData.percent, root.useTimeAware ? root.weeklyTimePct : undefined, modelData.severity)
                    }

                    Rectangle {
                        visible: root.useTimeAware && root.weeklyTimePct >= 0
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 1
                        y: parent.height - 1 - (parent.height - 2) * Math.min(Math.max(root.shownTime(root.weeklyTimePct), 0), 100) / 100
                        height: 2
                        color: Kirigami.Theme.textColor
                        opacity: 0.6
                    }
                }

                PlasmaComponents.Label {
                    anchors.centerIn: parent
                    text: Math.round(root.shown(modelData.percent))
                    font.pixelSize: compact.barFontSize
                    font.bold: true
                    color: Kirigami.Theme.textColor
                    style: Text.Outline
                    styleColor: Kirigami.Theme.backgroundColor
                }
            }
        }

        Item {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "bar" && root.dailyTarget !== null && root.metricsVisible
            Layout.preferredWidth: compact.barWidth
            Layout.preferredHeight: compact.barHeight
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Kirigami.Theme.backgroundColor
                border.color: Kirigami.Theme.disabledTextColor
                border.width: 1

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    height: Math.max((parent.height - 2) * Math.min(root.dailyTargetShown / 100, 1), 1)
                    radius: 2
                    color: root.dailyTargetColor
                }
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: root.dailyTargetNumber
                font.pixelSize: compact.barFontSize
                font.bold: true
                color: Kirigami.Theme.textColor
                style: Text.Outline
                styleColor: Kirigami.Theme.backgroundColor
            }

            // Bottom right, as on the ring: clear of a three-digit number
            PlasmaComponents.Label {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: 2
                anchors.bottomMargin: -1
                text: "1d"
                font.pixelSize: compact.todayLabelSize
                font.bold: true
                style: Text.Outline
                styleColor: Kirigami.Theme.backgroundColor
                opacity: 0.85
            }
        }

        // === SEGMENTS STYLE ===

        SegmentMeter {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "segments" && (Plasmoid.configuration.showSession !== false) && root.metricsVisible
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
            percent: root.shown(root.sessionUsagePercent)
            litColor: root.getUsageColor(root.sessionUsagePercent, root.useTimeAware ? root.sessionTimePct : undefined, root.sessionSeverity)
            numberColor: root.useTimeAware ? root.getUsageColor(root.sessionUsagePercent, root.sessionTimePct, root.sessionSeverity) : Kirigami.Theme.textColor
            stacked: compact.inVerticalPanel
            inverted: root.showRemaining
            segmentWidth: compact.segmentWidth
            segmentHeight: compact.segmentHeight
            segmentGap: compact.segmentGap
            numberGap: compact.numberGap
            fontSize: compact.textFontSize
        }

        SegmentMeter {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "segments" && (Plasmoid.configuration.showWeekly !== false) && root.metricsVisible
            Layout.leftMargin: !root.isVerticalLayout && Plasmoid.configuration.showSession !== false ? compact.itemGap : 0
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
            percent: root.shown(root.weeklyUsagePercent)
            litColor: root.getUsageColor(root.weeklyUsagePercent, root.useTimeAware ? root.weeklyTimePct : undefined, root.weeklySeverity)
            numberColor: root.useTimeAware ? root.getUsageColor(root.weeklyUsagePercent, root.weeklyTimePct, root.weeklySeverity) : Kirigami.Theme.textColor
            stacked: compact.inVerticalPanel
            inverted: root.showRemaining
            segmentWidth: compact.segmentWidth
            segmentHeight: compact.segmentHeight
            segmentGap: compact.segmentGap
            numberGap: compact.numberGap
            fontSize: compact.textFontSize
        }

        Repeater {
            model: root.modelLimits
            delegate: SegmentMeter {
                visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "segments" && root.isModelShownInPanel(modelData.label) && root.metricsVisible
                Layout.leftMargin: !root.isVerticalLayout && (Plasmoid.configuration.showSession !== false
                    || Plasmoid.configuration.showWeekly !== false || compact.modelShownBefore(index))
                    ? compact.itemGap : 0
                opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
                percent: root.shown(modelData.percent)
                litColor: root.getUsageColor(modelData.percent, root.useTimeAware ? root.weeklyTimePct : undefined, modelData.severity)
                numberColor: root.useTimeAware ? root.getUsageColor(modelData.percent, root.weeklyTimePct, modelData.severity) : Kirigami.Theme.textColor
                stacked: compact.inVerticalPanel
                inverted: root.showRemaining
                segmentWidth: compact.segmentWidth
                segmentHeight: compact.segmentHeight
                segmentGap: compact.segmentGap
                numberGap: compact.numberGap
                fontSize: compact.textFontSize
            }
        }

        SegmentMeter {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "segments" && root.dailyTarget !== null && root.metricsVisible
            Layout.leftMargin: !root.isVerticalLayout && compact.meterShownBeforeToday ? compact.itemGap : 0
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
            percent: root.dailyTargetShown
            numberText: root.dailyTargetNumber
            label: "1d"
            labelSize: compact.todayLabelSize
            litColor: root.dailyTargetColor
            numberColor: root.useTimeAware ? root.dailyTargetColor : Kirigami.Theme.textColor
            stacked: compact.inVerticalPanel
            inverted: root.showRemaining
            segmentWidth: compact.segmentWidth
            segmentHeight: compact.segmentHeight
            segmentGap: compact.segmentGap
            numberGap: compact.numberGap
            fontSize: compact.textFontSize
        }

        // === RING STYLE ===

        UsageRing {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "ring" && (Plasmoid.configuration.showSession !== false) && root.metricsVisible
            Layout.preferredWidth: compact.ringSize
            Layout.preferredHeight: compact.ringSize
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
            percent: root.shown(root.sessionUsagePercent)
            ringColor: root.getUsageColor(root.sessionUsagePercent, root.useTimeAware ? root.sessionTimePct : undefined, root.sessionSeverity)
            markerRel: root.useTimeAware && root.sessionTimePct >= 0 ? root.shownTime(root.sessionTimePct) / 100 : -1
            lineWidth: compact.ringLineWidth
            fontScale: compact.ringFontScale
            centerIcon: (Plasmoid.configuration.ringCenter || "percent").indexOf("logo") === 0
                ? Qt.resolvedUrl((Plasmoid.configuration.panelIcon || "claude") === "tile"
                ? "../icons/claude-tile.svg" : "../icons/claude.svg").toString()
                : ""
            centerPercentOverlay: (Plasmoid.configuration.ringCenter || "percent") === "logo_percent"
            logoScale: compact.ringLogoScale
            cornerLabel: Plasmoid.configuration.showWindowLabels === true ? "5h" : ""
        }

        UsageRing {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "ring" && (Plasmoid.configuration.showWeekly !== false) && root.metricsVisible
            Layout.preferredWidth: compact.ringSize
            Layout.preferredHeight: compact.ringSize
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
            percent: root.shown(root.weeklyUsagePercent)
            ringColor: root.getUsageColor(root.weeklyUsagePercent, root.useTimeAware ? root.weeklyTimePct : undefined, root.weeklySeverity)
            markerRel: root.useTimeAware && root.weeklyTimePct >= 0 ? root.shownTime(root.weeklyTimePct) / 100 : -1
            lineWidth: compact.ringLineWidth
            fontScale: compact.ringFontScale
            centerIcon: (Plasmoid.configuration.ringCenter || "percent").indexOf("logo") === 0
                ? Qt.resolvedUrl((Plasmoid.configuration.panelIcon || "claude") === "tile"
                ? "../icons/claude-tile.svg" : "../icons/claude.svg").toString()
                : ""
            centerPercentOverlay: (Plasmoid.configuration.ringCenter || "percent") === "logo_percent"
            logoScale: compact.ringLogoScale
            cornerLabel: Plasmoid.configuration.showWindowLabels === true ? "7d" : ""
        }

        Repeater {
            model: root.modelLimits
            delegate: UsageRing {
                visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "ring" && root.isModelShownInPanel(modelData.label) && root.metricsVisible
                Layout.preferredWidth: compact.ringSize
                Layout.preferredHeight: compact.ringSize
                opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
                percent: root.shown(modelData.percent)
                ringColor: root.getUsageColor(modelData.percent, root.useTimeAware ? root.weeklyTimePct : undefined, modelData.severity)
                markerRel: root.useTimeAware && root.weeklyTimePct >= 0 ? root.shownTime(root.weeklyTimePct) / 100 : -1
                lineWidth: compact.ringLineWidth
                fontScale: compact.ringFontScale
                centerIcon: (Plasmoid.configuration.ringCenter || "percent").indexOf("logo") === 0
                    ? Qt.resolvedUrl((Plasmoid.configuration.panelIcon || "claude") === "tile"
                    ? "../icons/claude-tile.svg" : "../icons/claude.svg").toString()
                    : ""
                centerPercentOverlay: (Plasmoid.configuration.ringCenter || "percent") === "logo_percent"
                logoScale: compact.ringLogoScale
            }
        }

        UsageRing {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.effectivePanelStyle === "ring" && root.dailyTarget !== null && root.metricsVisible
            Layout.preferredWidth: compact.ringSize
            Layout.preferredHeight: compact.ringSize
            opacity: (root.hasTokenError || root.hasRateLimitError) ? 0.5 : root.isStale ? 0.6 : 1.0
            percent: root.dailyTargetShown
            centerText: root.dailyTargetIdle ? root.dailyTargetNumber : ""
            ringColor: root.dailyTargetColor
            lineWidth: compact.ringLineWidth
            fontScale: compact.ringFontScale
            // Always labelled: without it the ring looks like a model limit's
            cornerLabel: "1d"
        }

        // === OPENCODE GROUP ===
        // A small separator gap, the OpenCode icon (its own provider icon),
        // then its rolling/weekly/monthly meters in the current panel style.

        Item {
            visible: root.opencodeIconShown && compact.opencodeAllowed && root.claudeShown
            Layout.preferredWidth: root.isVerticalLayout ? 2 : compact.providerGap
            Layout.preferredHeight: root.isVerticalLayout ? compact.providerGap : 2
        }

        Item {
            visible: root.opencodeIconShown && compact.opencodeAllowed && Plasmoid.configuration.showIcon !== false
            Layout.preferredWidth: compact.effectiveIconSize
            Layout.preferredHeight: compact.effectiveIconSize
            Layout.rightMargin: compact.itemGap

            Image {
                anchors.fill: parent
                source: compact.ocIcon
                sourceSize: Qt.size(parent.width * Screen.devicePixelRatio, parent.height * Screen.devicePixelRatio)
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
        }

        // --- OpenCode text style ---

        Rectangle {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocRolling && root.effectivePanelStyle === "text"
            Layout.preferredWidth: compact.dotSize
            Layout.preferredHeight: compact.dotSize
            radius: compact.dotSize / 2
            color: root.getUsageColor(root.opencode.rollingPercent, root.useTimeAware ? root.opencode.rollingTimePct : undefined)
            opacity: compact.ocOpacity
        }

        PlasmaComponents.Label {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocRolling && root.effectivePanelStyle === "text"
            text: Math.round(root.shown(root.opencode.rollingPercent)) + "%"
            font.pixelSize: compact.textFontSize
            font.bold: true
            color: root.useTimeAware ? root.getUsageColor(root.opencode.rollingPercent, root.opencode.rollingTimePct) : Kirigami.Theme.textColor
            opacity: compact.ocOpacity
        }

        PlasmaComponents.Label {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocRolling && compact.ocWeekly
                && !root.isVerticalLayout && root.effectivePanelStyle === "text"
            text: "|"
            opacity: root.opencode.isStale ? 0.35 : 0.5
            font.pixelSize: compact.textFontSize
        }

        Rectangle {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocWeekly && root.effectivePanelStyle === "text"
            Layout.preferredWidth: compact.dotSize
            Layout.preferredHeight: compact.dotSize
            radius: compact.dotSize / 2
            color: root.getUsageColor(root.opencode.weeklyPercent, root.useTimeAware ? root.opencode.weeklyTimePct : undefined)
            opacity: compact.ocOpacity
        }

        PlasmaComponents.Label {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocWeekly && root.effectivePanelStyle === "text"
            text: Math.round(root.shown(root.opencode.weeklyPercent)) + "%"
            font.pixelSize: compact.textFontSize
            font.bold: true
            color: root.useTimeAware ? root.getUsageColor(root.opencode.weeklyPercent, root.opencode.weeklyTimePct) : Kirigami.Theme.textColor
            opacity: compact.ocOpacity
        }

        Row {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocMonthly && root.effectivePanelStyle === "text"
            spacing: compact.itemGap

            PlasmaComponents.Label {
                visible: !root.isVerticalLayout && (compact.ocRolling || compact.ocWeekly)
                text: "|"
                opacity: root.opencode.isStale ? 0.35 : 0.5
                font.pixelSize: compact.textFontSize
            }

            Rectangle {
                width: compact.dotSize
                height: compact.dotSize
                radius: compact.dotSize / 2
                color: root.getUsageColor(root.opencode.monthlyPercent, root.useTimeAware ? root.opencode.monthlyTimePct : undefined)
                opacity: compact.ocOpacity
                anchors.verticalCenter: parent.verticalCenter
            }

            PlasmaComponents.Label {
                text: Math.round(root.shown(root.opencode.monthlyPercent)) + "%"
                font.pixelSize: compact.textFontSize
                font.bold: true
                color: root.useTimeAware ? root.getUsageColor(root.opencode.monthlyPercent, root.opencode.monthlyTimePct) : Kirigami.Theme.textColor
                opacity: compact.ocOpacity
            }
        }

        // --- OpenCode bar style ---

        Item {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocRolling && root.effectivePanelStyle === "bar"
            Layout.preferredWidth: compact.barWidth
            Layout.preferredHeight: compact.barHeight
            opacity: compact.ocOpacity

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Kirigami.Theme.backgroundColor
                border.color: Kirigami.Theme.disabledTextColor
                border.width: 1

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    height: Math.max((parent.height - 2) * Math.min(root.shown(root.opencode.rollingPercent) / 100, 1), 1)
                    radius: 2
                    color: root.getUsageColor(root.opencode.rollingPercent, root.useTimeAware ? root.opencode.rollingTimePct : undefined)
                }

                Rectangle {
                    visible: root.useTimeAware && root.opencode.rollingTimePct >= 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    y: parent.height - 1 - (parent.height - 2) * Math.min(Math.max(root.shownTime(root.opencode.rollingTimePct), 0), 100) / 100
                    height: 2
                    color: Kirigami.Theme.textColor
                    opacity: 0.6
                }
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: Math.round(root.shown(root.opencode.rollingPercent))
                font.pixelSize: compact.barFontSize
                font.bold: true
                color: Kirigami.Theme.textColor
                style: Text.Outline
                styleColor: Kirigami.Theme.backgroundColor
            }
        }

        Item {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocWeekly && root.effectivePanelStyle === "bar"
            Layout.preferredWidth: compact.barWidth
            Layout.preferredHeight: compact.barHeight
            opacity: compact.ocOpacity

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Kirigami.Theme.backgroundColor
                border.color: Kirigami.Theme.disabledTextColor
                border.width: 1

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    height: Math.max((parent.height - 2) * Math.min(root.shown(root.opencode.weeklyPercent) / 100, 1), 1)
                    radius: 2
                    color: root.getUsageColor(root.opencode.weeklyPercent, root.useTimeAware ? root.opencode.weeklyTimePct : undefined)
                }

                Rectangle {
                    visible: root.useTimeAware && root.opencode.weeklyTimePct >= 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    y: parent.height - 1 - (parent.height - 2) * Math.min(Math.max(root.shownTime(root.opencode.weeklyTimePct), 0), 100) / 100
                    height: 2
                    color: Kirigami.Theme.textColor
                    opacity: 0.6
                }
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: Math.round(root.shown(root.opencode.weeklyPercent))
                font.pixelSize: compact.barFontSize
                font.bold: true
                color: Kirigami.Theme.textColor
                style: Text.Outline
                styleColor: Kirigami.Theme.backgroundColor
            }
        }

        Item {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocMonthly && root.effectivePanelStyle === "bar"
            Layout.preferredWidth: compact.barWidth
            Layout.preferredHeight: compact.barHeight
            opacity: compact.ocOpacity

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Kirigami.Theme.backgroundColor
                border.color: Kirigami.Theme.disabledTextColor
                border.width: 1

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    height: Math.max((parent.height - 2) * Math.min(root.shown(root.opencode.monthlyPercent) / 100, 1), 1)
                    radius: 2
                    color: root.getUsageColor(root.opencode.monthlyPercent, root.useTimeAware ? root.opencode.monthlyTimePct : undefined)
                }

                Rectangle {
                    visible: root.useTimeAware && root.opencode.monthlyTimePct >= 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    y: parent.height - 1 - (parent.height - 2) * Math.min(Math.max(root.shownTime(root.opencode.monthlyTimePct), 0), 100) / 100
                    height: 2
                    color: Kirigami.Theme.textColor
                    opacity: 0.6
                }
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: Math.round(root.shown(root.opencode.monthlyPercent))
                font.pixelSize: compact.barFontSize
                font.bold: true
                color: Kirigami.Theme.textColor
                style: Text.Outline
                styleColor: Kirigami.Theme.backgroundColor
            }
        }

        // --- OpenCode segments style ---

        SegmentMeter {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocRolling && root.effectivePanelStyle === "segments"
            opacity: compact.ocOpacity
            percent: root.shown(root.opencode.rollingPercent)
            litColor: root.getUsageColor(root.opencode.rollingPercent, root.useTimeAware ? root.opencode.rollingTimePct : undefined)
            numberColor: root.useTimeAware ? root.getUsageColor(root.opencode.rollingPercent, root.opencode.rollingTimePct) : Kirigami.Theme.textColor
            stacked: compact.inVerticalPanel
            inverted: root.showRemaining
            segmentWidth: compact.segmentWidth
            segmentHeight: compact.segmentHeight
            segmentGap: compact.segmentGap
            numberGap: compact.numberGap
            fontSize: compact.textFontSize
        }

        SegmentMeter {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocWeekly && root.effectivePanelStyle === "segments"
            Layout.leftMargin: !root.isVerticalLayout && compact.ocRolling ? compact.itemGap : 0
            opacity: compact.ocOpacity
            percent: root.shown(root.opencode.weeklyPercent)
            litColor: root.getUsageColor(root.opencode.weeklyPercent, root.useTimeAware ? root.opencode.weeklyTimePct : undefined)
            numberColor: root.useTimeAware ? root.getUsageColor(root.opencode.weeklyPercent, root.opencode.weeklyTimePct) : Kirigami.Theme.textColor
            stacked: compact.inVerticalPanel
            inverted: root.showRemaining
            segmentWidth: compact.segmentWidth
            segmentHeight: compact.segmentHeight
            segmentGap: compact.segmentGap
            numberGap: compact.numberGap
            fontSize: compact.textFontSize
        }

        SegmentMeter {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocMonthly && root.effectivePanelStyle === "segments"
            Layout.leftMargin: !root.isVerticalLayout && (compact.ocRolling || compact.ocWeekly) ? compact.itemGap : 0
            opacity: compact.ocOpacity
            percent: root.shown(root.opencode.monthlyPercent)
            litColor: root.getUsageColor(root.opencode.monthlyPercent, root.useTimeAware ? root.opencode.monthlyTimePct : undefined)
            numberColor: root.useTimeAware ? root.getUsageColor(root.opencode.monthlyPercent, root.opencode.monthlyTimePct) : Kirigami.Theme.textColor
            stacked: compact.inVerticalPanel
            inverted: root.showRemaining
            segmentWidth: compact.segmentWidth
            segmentHeight: compact.segmentHeight
            segmentGap: compact.segmentGap
            numberGap: compact.numberGap
            fontSize: compact.textFontSize
        }

        // --- OpenCode ring style ---

        UsageRing {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocRolling && root.effectivePanelStyle === "ring"
            Layout.preferredWidth: compact.ringSize
            Layout.preferredHeight: compact.ringSize
            opacity: compact.ocOpacity
            percent: root.shown(root.opencode.rollingPercent)
            ringColor: root.getUsageColor(root.opencode.rollingPercent, root.useTimeAware ? root.opencode.rollingTimePct : undefined)
            markerRel: root.useTimeAware && root.opencode.rollingTimePct >= 0 ? root.shownTime(root.opencode.rollingTimePct) / 100 : -1
            lineWidth: compact.ringLineWidth
            fontScale: compact.ringFontScale
            centerIcon: (Plasmoid.configuration.ringCenter || "percent").indexOf("logo") === 0 ? compact.ocIcon : ""
            centerPercentOverlay: (Plasmoid.configuration.ringCenter || "percent") === "logo_percent"
            logoScale: compact.ringLogoScale
            cornerLabel: Plasmoid.configuration.showWindowLabels === true ? "5h" : ""
        }

        UsageRing {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocWeekly && root.effectivePanelStyle === "ring"
            Layout.preferredWidth: compact.ringSize
            Layout.preferredHeight: compact.ringSize
            opacity: compact.ocOpacity
            percent: root.shown(root.opencode.weeklyPercent)
            ringColor: root.getUsageColor(root.opencode.weeklyPercent, root.useTimeAware ? root.opencode.weeklyTimePct : undefined)
            markerRel: root.useTimeAware && root.opencode.weeklyTimePct >= 0 ? root.shownTime(root.opencode.weeklyTimePct) / 100 : -1
            lineWidth: compact.ringLineWidth
            fontScale: compact.ringFontScale
            centerIcon: (Plasmoid.configuration.ringCenter || "percent").indexOf("logo") === 0 ? compact.ocIcon : ""
            centerPercentOverlay: (Plasmoid.configuration.ringCenter || "percent") === "logo_percent"
            logoScale: compact.ringLogoScale
            cornerLabel: Plasmoid.configuration.showWindowLabels === true ? "7d" : ""
        }

        UsageRing {
            visible: root.opencodeUsageShown && compact.opencodeAllowed && compact.ocMonthly && root.effectivePanelStyle === "ring"
            Layout.preferredWidth: compact.ringSize
            Layout.preferredHeight: compact.ringSize
            opacity: compact.ocOpacity
            percent: root.shown(root.opencode.monthlyPercent)
            ringColor: root.getUsageColor(root.opencode.monthlyPercent, root.useTimeAware ? root.opencode.monthlyTimePct : undefined)
            markerRel: root.useTimeAware && root.opencode.monthlyTimePct >= 0 ? root.shownTime(root.opencode.monthlyTimePct) / 100 : -1
            lineWidth: compact.ringLineWidth
            fontScale: compact.ringFontScale
            centerIcon: (Plasmoid.configuration.ringCenter || "percent").indexOf("logo") === 0 ? compact.ocIcon : ""
            centerPercentOverlay: (Plasmoid.configuration.ringCenter || "percent") === "logo_percent"
            logoScale: compact.ringLogoScale
            cornerLabel: Plasmoid.configuration.showWindowLabels === true ? "30d" : ""
        }

        // Error text (non-token errors only)
        PlasmaComponents.Label {
            visible: root.claudeMeterShown && compact.claudeAllowed && root.showUsageStats && root.errorMsg !== "" && !root.hasTokenError && !root.hasRateLimitError
            text: root.errorMsg
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: Kirigami.Theme.negativeTextColor
        }
    }
}
