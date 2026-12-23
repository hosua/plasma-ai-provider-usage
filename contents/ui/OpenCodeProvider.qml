/*
    SPDX-FileCopyrightText: 2026 izll
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support
import "usageparse.js" as UsageParse

// Non-visual provider for OpenCode Go usage. It owns a one-shot executable
// DataSource per run (opencode_usage.sh, constant commands), its own refresh
// timer with back-off, in-flight guard and parsing, and exposes the parsed
// state to main.qml. `runState` avoids shadowing Item.state.
Item {
    id: provider
    visible: false
    width: 0
    height: 0

    readonly property string scriptPath: Qt.resolvedUrl("../scripts/opencode_usage.sh").toString().replace("file://", "")
    readonly property string usageCmd: "sh " + shQuote(scriptPath)
    readonly property string usageQuickCmd: "sh " + shQuote(scriptPath) + " poll-quick"
    readonly property string statsCmd: "sh " + shQuote(scriptPath) + " stats"

    // Set by main.qml: whether this provider's usage is actually shown
    // (has usage and allowed by process visibility).
    property bool usageShown: false

    function shQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    // Run guard / refresh
    property bool runInFlight: false
    property double runEndedAt: 0
    property double lastFetchTime: 0
    property bool hasPolled: false
    property int nocliBackoffPolls: 0
    property string pendingRunnerOutput: ""
    // Today's per-model token stats (`opencode stats --json --days 0 --models`)
    property bool statsRunInFlight: false
    property double statsRunEndedAt: 0
    property string pendingStatsOutput: ""
    property var tokenStats: []

    // Uses the global refreshInterval (minutes) like every other provider;
    // the back-off below may only make re-checks slower.
    readonly property int configuredIntervalSec: Math.max(1, Plasmoid.configuration.refreshInterval || 5) * 60
    readonly property int refreshIntervalSec: {
        if (provider.runState === "nocli")
            return Math.max(600, provider.configuredIntervalSec)
        if (provider.runState === "signedout" || provider.runState === "nogo")
            return Math.max(300, provider.configuredIntervalSec)
        return provider.configuredIntervalSec
    }
    readonly property double staleThresholdMs: provider.configuredIntervalSec * 1000 * 3

    // Parsed state. `runState` stays the last good state while stale data is
    // kept (configured stays true); errorMsg and isStale say a poll failed.
    property string runState: "idle"
    property string cliPath: ""
    property string cliVersion: ""
    property string workspaceId: ""
    // Weekly usage history for the 7-day trend: [{t, weekly}], per workspace
    property var usageSamples: []
    property string samplesKey: ""
    property string workspaceName: ""
    property string usageUrl: ""
    property var rolling: null
    property var weekly: null
    property var monthly: null
    property var budgets: []
    property string errorMsg: ""
    property bool isStale: false
    property double lastUpdated: 0
    property double nowTick: Date.now()
    property var alertedThresholds: ({})

    readonly property bool configured: provider.runState === "ok" && provider.cliPath !== ""
    readonly property bool hasRolling: provider.rolling !== null
    readonly property bool hasWeekly: provider.weekly !== null
    readonly property bool hasMonthly: provider.monthly !== null
    // Provider has usage to show (state ok with at least one meter/budget).
    // A stale error after good data keeps runState "ok", so it still counts.
    readonly property bool hasUsage: provider.configured
        && (provider.hasRolling || provider.hasWeekly || provider.hasMonthly
            || (provider.budgets && provider.budgets.length > 0))

    readonly property real rollingPercent: provider.rolling ? provider.rolling.percent : 0
    readonly property double rollingResetsAt: provider.rolling ? provider.rolling.resetsAt : 0
    readonly property bool rollingLimited: provider.rolling ? provider.rolling.limited : false
    readonly property real weeklyPercent: provider.weekly ? provider.weekly.percent : 0
    readonly property double weeklyResetsAt: provider.weekly ? provider.weekly.resetsAt : 0
    readonly property bool weeklyLimited: provider.weekly ? provider.weekly.limited : false
    readonly property real monthlyPercent: provider.monthly ? provider.monthly.percent : 0
    readonly property double monthlyResetsAt: provider.monthly ? provider.monthly.resetsAt : 0
    readonly property bool monthlyLimited: provider.monthly ? provider.monthly.limited : false

    readonly property string lastUpdatedText: provider.lastUpdated > 0
        ? Qt.formatTime(new Date(provider.lastUpdated), "hh:mm:ss") : ""

    // Time-proportional colour markers (5h, weekly and monthly windows)
    readonly property real rollingTimePct: provider.elapsedPct(provider.rollingResetsAt, 18000000)
    readonly property real weeklyTimePct: provider.elapsedPct(provider.weeklyResetsAt, 604800000)
    readonly property real monthlyTimePct: provider.elapsedPct(provider.monthlyResetsAt, 2592000000)

    readonly property bool useTimeAware: Plasmoid.configuration.useTimeAwareColors !== false

    function elapsedPct(resetMs, periodMs) {
        if (!resetMs || resetMs <= 0) return -1
        var remaining = resetMs - provider.nowTick
        if (remaining <= 0 || remaining > periodMs) return -1
        return Math.max(0, Math.min(100, (periodMs - remaining) / periodMs * 100))
    }

    Translations {
        id: providerTrans
        currentLanguage: Plasmoid.configuration.language || "system"
    }

    // One-shot runner, same pattern as usageRunner in main.qml: connected per
    // run and disconnected in onNewData. The command text is constant
    // (usageCmd or usageQuickCmd).
    Plasma5Support.DataSource {
        id: opencodeRunner
        engine: "executable"
        interval: 0
        connectedSources: []

        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            if (!provider.runInFlight) {
                console.log("OpenCode Usage: ignoring late result from an abandoned run")
                return
            }
            runWatchdog.stop()
            provider.pendingRunnerOutput = data["stdout"] || ""
            Qt.callLater(provider.finishRun)
        }
    }

    Timer {
        id: runWatchdog
        // Longer than the script's worst case (~47 s), so no live run is
        // abandoned.
        interval: 120000
        repeat: false
        onTriggered: {
            console.log("OpenCode Usage: usage run did not report back, allowing a new one")
            opencodeRunner.connectedSources = []
            provider.runInFlight = false
            provider.runEndedAt = Date.now()
            provider.pendingRunnerOutput = ""
            provider.applyPollError("timeout")
        }
    }

    // Per-model token stats: same one-shot pattern, refreshed at the global
    // refreshInterval (minutes) while OpenCode is configured.
    Plasma5Support.DataSource {
        id: opencodeStatsRunner
        engine: "executable"
        interval: 0
        connectedSources: []

        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            if (!provider.statsRunInFlight) return
            statsWatchdog.stop()
            provider.pendingStatsOutput = data["stdout"] || ""
            Qt.callLater(provider.finishStatsRun)
        }
    }

    Timer {
        id: statsWatchdog
        interval: 120000
        repeat: false
        onTriggered: {
            console.log("OpenCode Usage: token stats run did not report back, allowing a new one")
            opencodeStatsRunner.connectedSources = []
            provider.statsRunInFlight = false
            provider.statsRunEndedAt = Date.now()
            provider.pendingStatsOutput = ""
        }
    }

    Timer {
        id: statsTimer
        interval: provider.configuredIntervalSec * 1000
        running: provider.configured
        repeat: true
        onTriggered: provider.refreshTokenStats()
        onRunningChanged: if (running) provider.refreshTokenStats()
    }

    Timer {
        id: refreshTimer
        interval: provider.refreshIntervalSec * 1000
        running: true
        repeat: true
        onTriggered: provider.poll(false)
    }

    Timer {
        id: clockTimer
        interval: 30000
        running: true
        repeat: true
        onTriggered: {
            provider.nowTick = Date.now()
            if (provider.runState === "ok" && provider.lastUpdated > 0
                    && Date.now() - provider.lastUpdated > provider.staleThresholdMs)
                provider.isStale = true
        }
    }

    Component.onCompleted: {
        provider.poll(true)
    }

    Connections {
        target: Plasmoid.configuration
        function onRefreshIntervalChanged() {
            provider.poll(true)
            if (provider.configured) provider.refreshTokenStats()
        }
    }

    function poll(force) {
        if (provider.runInFlight) return
        var now = Date.now()
        if (!force && provider.lastFetchTime > 0 && now - provider.lastFetchTime < 5000) return
        // After a NOCLI result, a scheduled re-check skips the login shell,
        // except every 6th back-off poll (about once an hour at 10 min),
        // which does the full lookup. Refresh and settings changes are full.
        var quick = false
        if (!force && provider.runState === "nocli") {
            provider.nocliBackoffPolls++
            quick = provider.nocliBackoffPolls % 6 !== 0
        } else {
            provider.nocliBackoffPolls = 0
        }
        provider.runInFlight = true
        provider.lastFetchTime = now
        provider.runEndedAt = 0
        runWatchdog.restart()
        opencodeRunner.connectSource(quick ? provider.usageQuickCmd : provider.usageCmd)
    }

    function refreshTokenStats() {
        if (!provider.configured) return
        if (provider.statsRunInFlight) return
        provider.statsRunInFlight = true
        provider.statsRunEndedAt = 0
        statsWatchdog.restart()
        opencodeStatsRunner.connectSource(provider.statsCmd)
    }

    function finishRun() {
        provider.runInFlight = false
        provider.runEndedAt = Date.now()
        var out = provider.pendingRunnerOutput
        provider.pendingRunnerOutput = ""
        provider.handleRun(out)
    }

    function finishStatsRun() {
        provider.statsRunInFlight = false
        provider.statsRunEndedAt = Date.now()
        var out = provider.pendingStatsOutput
        provider.pendingStatsOutput = ""
        provider.handleStatsRun(out)
    }

    function handleStatsRun(stdout) {
        if (!provider.configured) return
        var text = String(stdout || "")
        if (!/(^|\n)STATS /.test(text) && !/^\s*\{/.test(text)) return
        try {
            provider.tokenStats = UsageParse.parseOpenCodeStats(text)
        } catch (e) {
            console.log("OpenCode Usage: token stats parse error:", e)
        }
    }

    function clearMeters() {
        provider.rolling = null
        provider.weekly = null
        provider.monthly = null
        provider.budgets = []
    }

    function applyPollError(message) {
        provider.hasPolled = true
        provider.nocliBackoffPolls = 0
        if (provider.runState === "ok" && provider.cliPath !== "") {
            // Keep the last good data, dimmed, with the error text.
            provider.errorMsg = message
            provider.isStale = true
        } else {
            provider.runState = "error"
            provider.errorMsg = message
            provider.isStale = false
            provider.lastUpdated = 0
            provider.alertedThresholds = ({})
            provider.clearMeters()
        }
    }

    function handleRun(stdout) {
        var r = UsageParse.parseOpenCodeRun(stdout)
        provider.hasPolled = true
        var wasNocli = provider.runState === "nocli"
        if (r.state !== "nocli" || !wasNocli) provider.nocliBackoffPolls = 0
        if (r.cliPath) provider.cliPath = r.cliPath
        if (r.cliVersion) provider.cliVersion = r.cliVersion

        if (r.state === "ok") {
            provider.runState = "ok"
            provider.workspaceId = r.workspaceId || ""
            provider.workspaceName = r.workspaceName || ""
            provider.usageUrl = r.usageUrl || ""
            provider.rolling = r.rolling
            provider.weekly = r.weekly
            provider.monthly = r.monthly
            provider.budgets = r.budgets || []
            provider.errorMsg = ""
            provider.isStale = false
            provider.lastUpdated = Date.now()
            provider.nowTick = provider.lastUpdated
            provider.addSample()
            Qt.callLater(provider.checkAlerts)
            return
        }

        if (r.state === "error") {
            provider.applyPollError(r.error || "error")
            return
        }

        // nocli / signedout / nogo: not configured, hide the metrics
        provider.runState = r.state
        provider.errorMsg = ""
        provider.isStale = false
        provider.lastUpdated = 0
        provider.alertedThresholds = ({})
        if (r.state === "nocli") {
            provider.cliPath = ""
            provider.cliVersion = ""
        }
        provider.workspaceId = ""
        provider.samplesKey = ""
        provider.usageSamples = []
        provider.workspaceName = r.workspaceName || ""
        provider.usageUrl = r.usageUrl || ""
        provider.clearMeters()
    }

    // The history is kept like Claude's: a sample every 15 minutes, 7 days of
    // them, in LocalStorage (else a hidden config entry), one per workspace.
    function readSamples(key) {
        var json = root.cacheStore ? root.cacheStore.read(key)
            : (Plasmoid.configuration.opencodeSamples || "")
        if (!json) return []
        try {
            var saved = JSON.parse(json)
            return saved.key === key && Array.isArray(saved.samples) ? saved.samples : []
        } catch (e) {
            console.log("OpenCode Usage: trend history parse error:", e)
            return []
        }
    }

    function addSample() {
        if (!provider.weekly) return
        var key = "opencode-samples-" + provider.workspaceId
        if (key !== provider.samplesKey) {
            provider.usageSamples = provider.readSamples(key)
            provider.samplesKey = key
        }
        var now = Date.now()
        var list = provider.usageSamples.filter(function(s) { return now - s.t < 604800000 })
        if (list.length > 0 && now - list[list.length - 1].t < 900000) return
        list.push({ t: now, weekly: provider.weekly.percent })
        provider.usageSamples = list
        var json = JSON.stringify({ key: key, samples: list })
        if (!root.cacheStore || !root.cacheStore.write(key, json))
            Plasmoid.configuration.opencodeSamples = json
    }

    function fieldAlert(field, label, percent, timePct, thresholds) {
        var alerted = provider.alertedThresholds
        var last = alerted[field] || 0

        if (percent < thresholds[0]) {
            if (last !== 0) {
                var reset = Object.assign({}, alerted)
                reset[field] = 0
                provider.alertedThresholds = reset
                if (last >= 95 && percent < 20)
                    root.sendNotification(providerTrans.tr("Quota Reset"), label + ": "
                        + providerTrans.tr("quota has been reset. OpenCode is ready to use again."))
            }
            return
        }

        var crossed = 0
        for (var i = 0; i < thresholds.length; i++) {
            if (percent >= thresholds[i]) crossed = thresholds[i]
        }
        if (crossed <= last) return

        var updated = Object.assign({}, alerted)
        updated[field] = crossed
        provider.alertedThresholds = updated

        if (provider.useTimeAware && crossed < 90 && timePct >= 0 && percent <= timePct) return

        root.sendNotification(providerTrans.tr("Usage Notice"), label + " "
            + providerTrans.tr("usage has reached") + " " + Math.round(percent) + "%")
    }

    function checkAlerts() {
        if (!provider.usageShown || provider.runState !== "ok" || !provider.configured)
            return
        if (provider.hasRolling)
            fieldAlert("rolling", providerTrans.tr("OpenCode") + " " + providerTrans.tr("Rolling (5h)"),
                provider.rollingPercent, provider.rollingTimePct, [50, 80, 95])
        if (provider.hasWeekly)
            fieldAlert("weekly", providerTrans.tr("OpenCode") + " " + providerTrans.tr("Weekly"),
                provider.weeklyPercent, provider.weeklyTimePct, [95])
        if (provider.hasMonthly)
            fieldAlert("monthly", providerTrans.tr("OpenCode") + " " + providerTrans.tr("Monthly"),
                provider.monthlyPercent, provider.monthlyTimePct, [95])
        var list = provider.budgets || []
        for (var j = 0; j < list.length; j++) {
            var budget = list[j]
            fieldAlert("budget_" + j, providerTrans.tr("OpenCode") + " " + providerTrans.tr("Budget"),
                budget.percent, -1, [50, 80, 95])
        }
    }
}
