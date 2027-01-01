import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.core as PlasmaCore
import "usageparse.js" as UsageParse

PlasmoidItem {
    id: root

    // Translations
    Translations {
        id: i18n
        currentLanguage: Plasmoid.configuration.language || "system"
    }

    // OpenCode Go usage (second provider)
    OpenCodeProvider {
        id: opencodeProvider
        usageShown: root.opencodeUsageShown
    }
    // Expose the provider object to the other QML files (ids are not properties)
    readonly property Item opencode: opencodeProvider

    property real sessionUsagePercent: 0
    property real weeklyUsagePercent: 0
    property real sonnetWeeklyPercent: 0
    property real opusWeeklyPercent: 0
    property string lastUpdate: ""
    property string planName: ""
    property string sessionReset: ""
    property string weeklyReset: ""
    property string errorMsg: ""
    property string apiKey: ""
    property string baseUrl: ""
    property bool isLoading: false
    property var sessionResetTime: null
    property var weeklyResetTime: null
    property bool hasSonnetData: false
    property bool hasOpusData: false
    property var modelLimits: []
    property var parsedQuickLinks: []

    // Model limits show whenever Claude reports them; hideModelLimits holds
    // the labels the user unticked on the Panel tab.
    function isModelShownInPanel(modelLabel) {
        var list = (Plasmoid.configuration.hideModelLimits || "").toString().split(",")
        for (var i = 0; i < list.length; i++) {
            if (list[i].trim() === modelLabel) return false
        }
        return true
    }

    // Old-shaped modelUsage rows use modelDisplayName(key) (e.g. "Fable 5")
    // while hideModelLimits stores the modelLimits label ("Fable").
    function isModelUsageShown(entry) {
        if (!entry) return false
        var lowerName = String(entry.name || "").toLowerCase()
        var lowerKey = String(entry.key || "").toLowerCase()
        var list = (Plasmoid.configuration.hideModelLimits || "").toString().split(",")
        for (var i = 0; i < list.length; i++) {
            var label = list[i].trim().toLowerCase()
            if (label === "") continue
            if (label === lowerKey || label === lowerName
                    || lowerName.indexOf(label + " ") === 0)
                return false
        }
        return true
    }

    function reloadQuickLinks() {
        try { parsedQuickLinks = JSON.parse(Plasmoid.configuration.quickLinks || "[]") }
        catch (e) { parsedQuickLinks = [] }
    }

    Connections {
        target: Plasmoid.configuration
        function onQuickLinksChanged() { root.reloadQuickLinks() }
    }

    property bool claudeRunning: true
    readonly property string processVis: Plasmoid.configuration.processVisibility || "always"
    readonly property bool showUsageStats: root.processVis === "always" || root.claudeRunning

    // Provider visibility. A provider has usage only when it actually has
    // something to show; not installed / signed out / no subscription / no
    // data show nothing at all. Real errors on top of cached or previously
    // loaded usage still count as usage (as does Claude's re-login-required
    // state, which implies the account had a subscription).
    property bool claudeUsageData: false
    property bool claudeSettled: false
    property bool hasTokenError: false
    property bool legacyCacheReadPending: false
    readonly property bool claudeHasUsage: root.baseUrl !== ""
        ? (root.claudeUsageData || root.hasTokenError)
        : (!root.signedOut && !root.claudeCliMissing && (root.claudeUsageData || root.hasTokenError))
    // Before Claude's first definitive result (loading, CLI check not done,
    // legacy cache read pending) Claude counts as shown so startup looks as
    // before: Claude icon and loading state, never a neutral-message flash.
    // Custom-endpoint users do not need the CLI (baseUrl non-empty skips the
    // signedOut/claudeCliMissing guards).
    readonly property bool claudePending: !root.claudeSettled && !root.claudeUsageData && !root.hasTokenError
        && (root.baseUrl !== "" || (!root.signedOut && !root.claudeCliMissing))
        && (root.isLoading || !root.cliChecked || root.legacyCacheReadPending)
    readonly property bool claudeReLoginOnly: root.hasTokenError && !root.claudeUsageData
    readonly property bool claudeMeterShown: root.claudeUsageData || root.claudePending
    readonly property bool opencodeHasUsage: root.opencode.hasUsage
    readonly property bool opencodePending: !root.opencode.hasPolled
    // Neutral state only once every provider has settled to no usage.
    readonly property bool noProviderUsage: !root.claudeHasUsage && !root.claudePending
        && !root.opencodeHasUsage && !root.opencodePending
    // Panel generic icon whenever no provider draws anything in the panel,
    // even while OpenCode is still pending.
    readonly property bool noPanelProvider: !root.claudeShown && !root.opencodeHasUsage
    readonly property bool claudeShown: root.claudeHasUsage || root.claudePending
    readonly property bool claudeIconShown: root.claudeShown
        && (root.processVis !== "fully_hidden" || root.claudeRunning)
    // Shared processVisibility applies per provider (Claude checks Claude
    // processes, OpenCode checks its own). hide_usage hides only the meters
    // while not running; fully_hidden hides that provider's group.
    readonly property bool opencodeProcessAllowed: root.processVis === "always" || root.opencodeRunning
    readonly property bool opencodeUsageShown: root.opencodeHasUsage && root.opencodeProcessAllowed
    readonly property bool opencodeIconShown: root.opencodeHasUsage
        && (root.processVis !== "fully_hidden" || root.opencodeRunning)
    property bool hasRateLimitError: false
    property bool hasNetworkError: false
    // An error can be known with errorMsg empty (token, rate limit, network)
    readonly property bool hasKnownError: root.errorMsg !== "" || root.hasTokenError
        || root.hasRateLimitError || root.hasNetworkError
    // Claude Code has no usable sign-in: never signed in, signed out, or the
    // sign-in ran out (`claude auth status` then reports loggedIn false with
    // a past loginExpiresAt). The popup offers a "Sign in" button and
    // authWatcher picks the new sign-in up by itself.
    property bool signedOut: false
    // Signed-in method and a fingerprint of the auth status from the latest
    // usage run (usageparse.js authFingerprint). "Reload session" polls
    // auth status for a few minutes and refreshes when the sign-in changes.
    property string claudeAuthMethod: ""
    property string claudeAuthFingerprint: ""
    // Last account that answered auth status, to clear a stale plan only
    // when the account changes (not when a known account reports no plan).
    property string claudeAccountId: ""
    property bool reloginWatchActive: false
    property string reloginBaseline: ""
    property bool reloginBaselineSet: false
    property bool reloginTerminalPending: false
    property bool reloginOpenLocked: false
    // Only for a Claude.ai sign-in through Claude Code, not a custom endpoint
    readonly property bool canReloadSession: root.claudeAuthMethod === "claude.ai"
        && root.baseUrl === "" && !root.signedOut && !root.claudeCliMissing
    // Ignore clicks while the first auth check is still pending, and keep
    // the button disabled for a few seconds after opening a terminal so a
    // double click does not launch two terminals.
    readonly property bool reloadSessionDisabled: root.reloginTerminalPending || root.reloginOpenLocked
    property string loginEndedReason: ""
    // A sign-in worked since the widget started, so losing it is notified
    property bool wasSignedIn: false
    // usage_report.sh is running (one run at a time), and when the last one
    // ended: processChecker ignores claude processes meanwhile (our own run).
    property bool usageRunInFlight: false
    property double usageRunEndedAt: 0
    // A /usage run took turns or cost money: polling stops (see usage_report.sh)
    property bool usageUnsafe: false
    // No session row in the report: the 5-hour window has not started
    property bool sessionIdle: false
    property int rateLimitRetryCount: 0
    property int rateLimitRetryMs: 0
    property double lastFetchTime: 0
    property double lastSuccessTime: 0
    property bool isStale: false
    readonly property int minFetchIntervalMs: 55000
    readonly property int staleThresholdMs: root.hasRateLimitError && root.rateLimitRetryMs > 0
        ? root.rateLimitRetryMs + 60000
        : root.usageIntervalMs * 3

    // signedOut is part of authWatcher's connectedSources, and both functions
    // are called from data handlers, so the flag changes after the delivery
    // (see authWatcher).
    function markSignedOut(reason, notify) {
        root.loginEndedReason = reason || ""
        root.wasSignedIn = false
        root.accountEmail = ""
        root.claudeAuthMethod = ""
        root.claudeAuthFingerprint = ""
        root.claudeSettled = true
        root.claudeUsageData = false
        root.errorMsg = root.loginEndedReason === "time_limit" ? i18n.tr("Sign-in expired") : i18n.tr("Not logged in")
        root.isLoading = false
        if (notify) sendNotification(root.errorMsg, root.signInHint)
        // A pending rate limit no longer matters, and its state would keep the
        // error box (and the Sign in button) hidden. signedOut is set first so
        // authWatcher stays connected throughout.
        Qt.callLater(function() {
            root.signedOut = true
            root.stopReloginWatch()
            root.hasRateLimitError = false
            root.rateLimitRetryCount = 0
            root.rateLimitRetryMs = 0
        })
    }

    function markSignedIn() {
        if (root.signedOut) Qt.callLater(function() { root.signedOut = false })
        root.loginEndedReason = ""
        root.wasSignedIn = true
    }

    readonly property string signInHint: root.showCliMissing
        ? i18n.tr("This widget shows Claude Code's usage. Install Claude Code and sign in to it; the desktop app's sign-in is separate.")
        : i18n.tr("Sign in to Claude Code to see usage. The desktop app's sign-in is separate.")
    // Shown instead of errorMsg while signed out without the Claude Code CLI
    readonly property string errorTitle: root.signedOut && root.showCliMissing
        ? i18n.tr("Claude Code not installed") : root.errorMsg

    // Claude Code CLI on PATH, looked up through a login shell like the
    // terminal buttons use. Checked at startup and, while it is missing,
    // every 5 minutes, so installing it is noticed without a restart. The
    // usage itself comes from the CLI (usage_report.sh prints NOCLI without
    // it), as do signing in and the terminal buttons.
    property bool cliChecked: false
    property bool claudeCliMissing: false
    readonly property bool showCliMissing: root.claudeCliMissing && !root.baseUrl
    readonly property string claudeInstallUrl: "https://code.claude.com/docs/en/setup"

    Plasma5Support.DataSource {
        id: cliChecker
        engine: "executable"
        interval: 300000
        // The runner's own lookup (PATH, ~/.local/bin, ~/.claude/local, a
        // login shell), so this check and the usage run never disagree
        connectedSources: !root.cliChecked || root.claudeCliMissing
            ? [root.usageWhichCmd] : []

        // Both flags feed connectedSources, so they change after the
        // delivery (see authWatcher).
        onNewData: function(sourceName, data) {
            var missing = (data["stdout"] || "").trim().indexOf("CLI ") !== 0
            if (missing && !root.claudeCliMissing) console.log("Claude Usage: Claude Code CLI not found")
            Qt.callLater(function() {
                root.cliChecked = true
                root.claudeCliMissing = missing
            })
        }
    }

    // v2.0: dynamic model breakdown, trend history, account email, update check
    property var modelUsage: []
    property var usageSamples: []
    property string accountEmail: ""
    property string latestVersion: ""
    readonly property bool updateAvailable: Plasmoid.configuration.enableUpdateCheck !== false
        && root.claudeVersion !== "" && root.latestVersion !== ""
        && isNewerVersion(root.latestVersion, root.claudeVersion)
    readonly property bool metricsVisible: root.errorMsg === "" || root.hasTokenError || root.hasRateLimitError || root.hasNetworkError

    property var tokenStats: []
    readonly property var tokenStatsAll: {
        var list = []
        if (root.claudeMeterShown) {
            for (var i = 0; i < root.tokenStats.length; i++) {
                var s = root.tokenStats[i]
                list.push({ name: s.name, model: s.model, provider: "", input: s.input || 0,
                            output: s.output || 0, total: s.total || 0, isOpenCode: false })
            }
        }
        if (root.opencodeHasUsage) {
            var ocStats = root.opencode.tokenStats || []
            for (var j = 0; j < ocStats.length; j++) {
                var o = ocStats[j]
                list.push({ name: o.name, model: o.name, provider: o.provider || "", input: o.input || 0,
                            output: o.output || 0, total: o.total || 0, isOpenCode: true })
            }
        }
        return list
    }
    readonly property bool hasTokenStats: root.tokenStatsAll.length > 0

    readonly property string claudeUsageUrl: root.baseUrl ? "" : "https://claude.ai/settings/usage"

    // 7-day trend: one line per provider with at least two samples
    readonly property var trendSeries: {
        var list = []
        if (root.claudeMeterShown && root.usageSamples.length >= 2)
            list.push({ name: "Claude", color: "#D97757", samples: root.usageSamples,
                        resetTime: root.useTimeAware ? root.weeklyResetTime : null })
        if (root.opencodeHasUsage && root.opencode.usageSamples.length >= 2)
            list.push({ name: "OpenCode", color: "#4C9BE8", samples: root.opencode.usageSamples,
                        resetTime: root.useTimeAware && root.opencode.weeklyResetsAt > 0
                            ? new Date(root.opencode.weeklyResetsAt) : null })
        // A lone pace line is neutral; with two, each takes its line's colour
        var both = list.length > 1
        return list.map(function(s) {
            s.paceColor = Qt.alpha(both ? s.color : Kirigami.Theme.textColor, both ? 0.6 : 0.5)
            return s
        })
    }
    readonly property bool hasTrend: root.trendSeries.length > 0

    // CLI versions card: one group per provider
    readonly property var installationGroups: {
        var groups = []
        if (root.claudeShown && root.installations.length > 0)
            groups.push({ title: "Claude Code", rows: root.installations })
        if (root.opencodeHasUsage && root.opencode.cliVersion !== "")
            groups.push({ title: "OpenCode", rows: [{ name: "CLI", version: root.opencode.cliVersion }] })
        return groups
    }
    property bool sessionActive: false  // is_active: the limit that binds right now
    property bool weeklyActive: false
    property string sessionSeverity: ""  // server-side level from the limits array, e.g. "normal"
    property string weeklySeverity: ""

    // v2.1: time-aware coloring, extra usage, installations, notifications
    property double nowTick: Date.now()
    readonly property real sessionTimePct: elapsedPct(root.sessionResetTime, 18000000)
    readonly property real weeklyTimePct: elapsedPct(root.weeklyResetTime, 604800000)
    readonly property bool showDailyTarget: Plasmoid.configuration.showDailyTarget === true
    readonly property var dailyTarget: root.showDailyTarget
        ? computeDailyTarget(root.weeklyResetTime, root.weeklyUsagePercent, root.usageSamples,
                             Plasmoid.configuration.dailyTargetDays || "mon-fri", root.nowTick)
        : null
    // Today's usage against today's allowance: 0% at the start of the day,
    // 100% when weekly usage reaches the target for the end of today
    readonly property real dailyTargetPct: root.dailyTarget ? root.dailyTarget.pct : 0
    // An idle day off (target reached, nothing used today) shows a dash
    readonly property bool dailyTargetIdle: root.dailyTarget !== null && root.dailyTarget.idle
    readonly property real dailyTargetShown: root.dailyTargetIdle ? 0 : root.shown(root.dailyTargetPct)
    readonly property string dailyTargetNumber: root.dailyTargetIdle ? "\u2014" : Math.round(root.dailyTargetShown).toString()
    readonly property string dailyTargetText: root.dailyTargetNumber + (root.dailyTargetIdle ? "" : "%")
    readonly property color dailyTargetColor: root.dailyTargetIdle ? Kirigami.Theme.disabledTextColor
        : root.getUsageColor(root.dailyTargetPct, 100)
    property bool extraEnabled: false
    property real extraUsedCents: 0
    property real extraLimitCents: 0
    property string extraCurrency: "USD"
    property int extraDecimals: 2
    property string extraDisabledReason: ""  // e.g. "out_of_credits"; empty when enabled or turned off by the user (custom endpoint only)
    property bool extraUnlimited: false  // extra usage on without a monthly cap
    readonly property bool extraVisible: root.extraEnabled || (root.extraDisabledReason !== "" && root.extraLimitCents > 0)
    readonly property real extraPercent: root.extraLimitCents > 0 ? root.extraUsedCents / root.extraLimitCents * 100 : 0
    readonly property string extraLimitText: root.extraUnlimited ? i18n.tr("Unlimited") : root.formatMoney(root.extraLimitCents)
    property var installations: []
    property var alertedThresholds: ({})

    // Cache. Saving it must not run a process: it used to be written with
    // `echo '<json>' > file`, so every save was a new executable source named
    // after the whole JSON (12-20 KB with the trend samples), and
    // plasma5support keeps every source name it has seen as a property of each
    // DataSource in plasmashell, which grew by megabytes per save.
    //
    // It lives in LocalStorage (SQLite), shared by the instances that show the
    // same account (the key follows the old per-instance file rule). Without
    // the LocalStorage module it falls back to a hidden config entry, which
    // 2.5.2 used. The old cache file is still read once, to carry it over.
    Loader {
        id: cacheStoreLoader
        source: "CacheStore.qml"
        onLoaded: item.dbName = "ClaudeUsageWidget"
    }
    readonly property var cacheStore: cacheStoreLoader.status === Loader.Ready ? cacheStoreLoader.item : null
    readonly property string cacheKey: root.configuredClaudePath ? "cache-" + Plasmoid.id : "cache"
    property string lastSavedCache: ""

    // The config copy is only needed without LocalStorage
    function dropConfigCache() {
        if ((Plasmoid.configuration.usageCache || "") !== "" || (Plasmoid.configuration.usageCacheTime || "") !== "") {
            Plasmoid.configuration.usageCache = ""
            Plasmoid.configuration.usageCacheTime = ""
        }
    }

    function applyCache(cache, timestamp) {
        var age = Date.now() - (timestamp || 0)
        if (age >= 86400000) {
            console.log("Claude Usage: Cache too old, ignoring")
            return
        }
        root.claudeSettled = true
        root.claudeUsageData = true
        root.sessionUsagePercent = cache.session || 0
        root.weeklyUsagePercent = cache.weekly || 0
        root.sonnetWeeklyPercent = cache.sonnet || 0
        root.opusWeeklyPercent = cache.opus || 0
        root.hasSonnetData = cache.hasSonnet || false
        root.hasOpusData = cache.hasOpus || false
        if (cache.modelLimits) {
            root.modelLimits = cache.modelLimits
        } else {
            var legacyLimits = []
            if (cache.hasSonnet) legacyLimits.push({ label: "Sonnet", percent: cache.sonnet || 0 })
            if (cache.hasOpus) legacyLimits.push({ label: "Opus", percent: cache.opus || 0 })
            root.modelLimits = legacyLimits
        }
        root.modelUsage = cache.models || []
        root.sessionActive = cache.sessionActive || false
        root.sessionIdle = cache.sessionIdle || false
        root.weeklyActive = cache.weeklyActive || false
        root.sessionSeverity = cache.sessionSeverity || ""
        root.weeklySeverity = cache.weeklySeverity || ""
        root.usageSamples = cache.samples || []
        root.extraEnabled = cache.extraEnabled || false
        root.extraUsedCents = cache.extraUsed || 0
        root.extraLimitCents = cache.extraLimit || 0
        root.extraCurrency = cache.extraCurrency || "USD"
        root.extraDecimals = typeof cache.extraDecimals === "number" ? cache.extraDecimals : 2
        root.extraDisabledReason = cache.extraDisabledReason || ""
        root.extraUnlimited = cache.extraUnlimited || false
        root.planName = cache.plan || ""
        root.sessionReset = cache.sessionReset || ""
        root.weeklyReset = cache.weeklyReset || ""
        root.sessionResetTime = cache.sessionResetTs ? new Date(cache.sessionResetTs) : null
        root.weeklyResetTime = cache.weeklyResetTs ? new Date(cache.weeklyResetTs) : null
        root.lastSuccessTime = timestamp
        root.lastUpdate = Qt.formatTime(new Date(timestamp), "hh:mm:ss") + " *"
        root.isStale = age > root.staleThresholdMs
        console.log("Claude Usage: Loaded cache, age:", Math.round(age/60000), "min, stale:", root.isStale)
    }

    function loadCache() {
        if (root.cacheStore) {
            var json = root.cacheStore.read(root.cacheKey)
            if (json.length > 10) {
                try {
                    var cache = JSON.parse(json)
                    applyCache(cache, cache.timestamp)
                    dropConfigCache()
                    return
                } catch (e) {
                    console.log("Claude Usage: Cache parse error:", e)
                }
            }
        }
        // No LocalStorage row yet: the config entry of 2.5.2, else the old file
        var stored = Plasmoid.configuration.usageCache || ""
        if (stored.length > 10) {
            try {
                applyCache(JSON.parse(stored), Number(Plasmoid.configuration.usageCacheTime) || 0)
                root.lastSavedCache = stored
                return
            } catch (e) {
                console.log("Claude Usage: Cache parse error:", e)
            }
        }
        root.legacyCacheReadPending = true
        cacheReader.connectSource("cat " + root.cacheFileExpr + " 2>/dev/null")
    }

    // Reads the cache file of earlier versions (once, until the first save)
    Plasma5Support.DataSource {
        id: cacheReader
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            var stdout = (data["stdout"] || "").trim()
            disconnectSource(sourceName)
            root.legacyCacheReadPending = false
            if (stdout.length > 10) {
                try {
                    var cache = JSON.parse(stdout)
                    applyCache(cache, cache.timestamp)
                } catch (e) {
                    console.log("Claude Usage: Cache parse error:", e)
                }
            }
        }
    }

    function saveCache() {
        var cache = {
            session: root.sessionUsagePercent,
            weekly: root.weeklyUsagePercent,
            sonnet: root.sonnetWeeklyPercent,
            opus: root.opusWeeklyPercent,
            hasSonnet: root.hasSonnetData,
            hasOpus: root.hasOpusData,
            modelLimits: root.modelLimits,
            plan: root.planName,
            sessionReset: root.sessionReset,
            weeklyReset: root.weeklyReset,
            sessionResetTs: root.sessionResetTime ? root.sessionResetTime.getTime() : null,
            weeklyResetTs: root.weeklyResetTime ? root.weeklyResetTime.getTime() : null,
            models: root.modelUsage,
            sessionActive: root.sessionActive,
            sessionIdle: root.sessionIdle,
            weeklyActive: root.weeklyActive,
            sessionSeverity: root.sessionSeverity,
            weeklySeverity: root.weeklySeverity,
            samples: root.usageSamples,
            extraEnabled: root.extraEnabled,
            extraUsed: root.extraUsedCents,
            extraLimit: root.extraLimitCents,
            extraCurrency: root.extraCurrency,
            extraDecimals: root.extraDecimals,
            extraDisabledReason: root.extraDisabledReason,
            extraUnlimited: root.extraUnlimited
        }
        // Model names for the settings page
        // Rows that are only a kind (e.g. "Team weekly") are no model
        var known = (root.modelLimits || []).filter(function(m) { return m.scope !== "" })
            .map(function(m) { return m.label || "" })
            .filter(function(n) { return n !== "" }).join(",")
        if (known !== "" && known !== Plasmoid.configuration.knownModels)
            Plasmoid.configuration.knownModels = known

        if (root.cacheStore) {
            // The age decides whether the cached values are shown after a restart.
            cache.timestamp = Date.now()
            if (root.cacheStore.write(root.cacheKey, JSON.stringify(cache))) {
                dropConfigCache()
                return
            }
        }
        // Without LocalStorage: the config entry, written only when the data
        // changes, its timestamp separately
        var json = JSON.stringify(cache)
        if (json !== root.lastSavedCache) {
            Plasmoid.configuration.usageCache = json
            root.lastSavedCache = json
        }
        Plasmoid.configuration.usageCacheTime = String(Date.now())
    }

    // Stale checker
    Timer {
        id: staleTimer
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            if (root.lastSuccessTime > 0) {
                root.isStale = (Date.now() - root.lastSuccessTime) > root.staleThresholdMs
            }
        }
    }

    // Auth watcher
    // Polled only while signed out: `claude auth status --json` through the
    // runner (0.05 s, local), so signing in brings the usage back by itself.
    // A persistent source re-run by the engine, so plasma5support does not
    // add and remove one every minute.
    Plasma5Support.DataSource {
        id: authWatcher
        engine: "executable"
        interval: 60000
        connectedSources: root.signedOut && !root.baseUrl && !root.claudeCliMissing ? [root.usageAuthCmd] : []

        onNewData: function(sourceName, data) {
            var run = UsageParse.parseRunnerOutput(data["stdout"] || "")
            if (run.auth && run.auth.rc === 0 && run.auth.data && run.auth.data.loggedIn) {
                console.log("Claude Usage: Claude Code sign-in detected, reloading")
                // Clearing signedOut disconnects this source, and
                // plasma5support deletes the relay that is delivering this
                // data. The relay writes to itself once this handler
                // returns, so the reset waits until then (#32).
                Qt.callLater(function() {
                    root.markSignedIn()
                    root.refresh()
                })
            }
        }
    }

    // Reload session: while already signed in, authWatcher is not connected
    // (it only runs while signed out). Clicking Reload session clears the
    // baseline, starts this watcher and opens `claude auth login` in a
    // terminal once the first fresh auth status arrives (or after ~5 s if
    // none does), exactly once per click. It then polls `claude auth status
    // --json` through the runner's constant auth command for up to 5 minutes.
    // On every fingerprint change it updates the baseline, marks signed in
    // and runs a forced refresh, then keeps watching: an automatic token
    // refresh also changes loginExpiresAt, so stopping at the first change
    // would miss later sign-ins. A cancelled login leaves the fingerprint
    // unchanged and the timer ends the watch. This source never changes its
    // own connectedSources from onNewData (#32); markSignedOut stops the
    // watch through Qt.callLater.
    readonly property int reloginWatchMs: 300000
    readonly property int reloginOpenDelayMs: 5000
    readonly property int reloginOpenLockMs: 10000
    Plasma5Support.DataSource {
        id: reloginWatcher
        engine: "executable"
        interval: 5000
        connectedSources: root.reloginWatchActive && !root.baseUrl && !root.claudeCliMissing
            ? [root.usageAuthCmd] : []

        onNewData: function(sourceName, data) {
            if (!root.reloginWatchActive) return
            var run = UsageParse.parseRunnerOutput(data["stdout"] || "")
            if (!run.auth || run.auth.rc !== 0 || !run.auth.data || !run.auth.data.loggedIn) return
            var fp = UsageParse.authFingerprint(run.auth.data)
            if (fp === "" || fp === "out") return
            if (!root.reloginBaselineSet) {
                root.reloginBaseline = fp
                root.reloginBaselineSet = true
                if (root.reloginTerminalPending)
                    Qt.callLater(function() { root.openReloginTerminal() })
                return
            }
            if (fp !== root.reloginBaseline) {
                console.log("Claude Usage: Claude Code sign-in changed, reloading usage and plan")
                Qt.callLater(function() {
                    if (!root.reloginWatchActive || !root.reloginBaselineSet) return
                    if (fp === root.reloginBaseline) return
                    // Leave the baseline untouched while a usage run is in
                    // flight; the next poll sees the change again and retries.
                    if (root.usageRunInFlight) return
                    root.reloginBaseline = fp
                    root.markSignedIn()
                    root.refresh()
                })
            }
        }
    }

    Timer {
        id: reloginOpenTimer
        interval: root.reloginOpenDelayMs
        repeat: false
        onTriggered: root.openReloginTerminal()
    }

    Timer {
        id: reloginOpenLockTimer
        interval: root.reloginOpenLockMs
        repeat: false
        onTriggered: root.reloginOpenLocked = false
    }

    Timer {
        id: reloginWatchTimer
        interval: root.reloginWatchMs
        repeat: false
        onTriggered: {
            if (root.reloginWatchActive) console.log("Claude Usage: Reload session timed out, keeping the current sign-in")
            root.stopReloginWatch()
        }
    }

    // Process checker: is a Claude Code process (not the widget's own) running?
    // Drives the visibility setting and the idle rate (usageIntervalMs), so it
    // runs in every visibility mode, as one persistent source.
    // The widget's own `claude -p /usage` and `claude auth status` runs are
    // filtered out by their arguments, and the result is ignored while a run
    // is in flight and for 10 s after it, so they never count as "Claude is
    // running" (the hide modes would flicker and every run start another).
    readonly property int ownRunGraceMs: 10000
    // Any Claude Code process, whatever the visibility setting. Assumed
    // running until the first check.
    property bool claudeProcessRunning: true

    Plasma5Support.DataSource {
        id: processChecker
        engine: "executable"
        interval: Math.max(Plasmoid.configuration.processCheckInterval || 30, 5) * 1000
        connectedSources: ["pgrep -ax claude 2>/dev/null | grep -v -e ' -p /usage --output-format stream-json' -e ' auth status --json'"]

        onNewData: function(sourceName, data) {
            var stdout = data["stdout"] || ""

            if (root.usageRunInFlight || Date.now() - root.usageRunEndedAt < root.ownRunGraceMs) return

            var running = stdout.trim().length > 0
            var wasRunning = root.claudeProcessRunning
            root.claudeProcessRunning = running

            var vis = Plasmoid.configuration.processVisibility || "always"
            if (vis !== "always") {
                root.claudeRunning = running
            }
            root.updateWidgetStatus()

            // Back from the idle rate: fetch now
            if (running && !wasRunning) {
                loadUsage(false)
            }
        }
    }

    // OpenCode process visibility (shared processVisibility): an interactive
    // OpenCode CLI or the desktop app, not the permanent background service
    // (`opencode serve --service`), not `opencode api`, and not acp/service
    // helpers. The widget's own `opencode api` run is ignored while a poll is
    // in flight and for 10 s after, like processChecker above.
    property bool opencodeRunning: true

    // In fully_hidden mode the widget hides when a provider has usage but no
    // provider's group is currently shown (none of them is running). With no
    // provider having usage the widget stays visible as the generic icon.
    readonly property bool processHidden: root.processVis === "fully_hidden"
        && (root.claudeHasUsage || root.opencodeHasUsage)
        && !root.claudeIconShown && !root.opencodeIconShown
    onProcessHiddenChanged: root.updateWidgetStatus()

    Plasma5Support.DataSource {
        id: opencodeProcessChecker
        engine: "executable"
        interval: Math.max(Plasmoid.configuration.processCheckInterval || 30, 5) * 1000
        connectedSources: (opencodeProvider.runState === "nocli"
            || !opencodeProvider.configured) ? []
            : ["ps -eww -o args= 2>/dev/null | awk '{ exe=$1; sub(/^.*[/]/, \"\", exe); if (exe != \"opencode\" && exe != \"ai.opencode\") next; for (i=2; i<=NF; i++) { if ($i == \"serve\" || $i == \"api\" || $i == \"acp\" || $i == \"service\" || $i == \"--service\") next } print 1; exit }'"]

        onNewData: function(sourceName, data) {
            if (opencodeProvider.runInFlight || Date.now() - opencodeProvider.runEndedAt < root.ownRunGraceMs) return
            var running = (data["stdout"] || "").trim().length > 0
            root.opencodeRunning = running
            root.updateWidgetStatus()
        }
    }

    // processChecker runs as soon as its source is connected and corrects the
    // status from there; until then the last known state is used.
    function updateWidgetStatus() {
        Plasmoid.status = root.processHidden ? PlasmaCore.Types.HiddenStatus : PlasmaCore.Types.ActiveStatus
    }

    function updateProcessVisibility() {
        var vis = Plasmoid.configuration.processVisibility || "always"
        if (vis === "always") {
            root.claudeRunning = true
        }
        root.updateWidgetStatus()
    }

    Connections {
        target: Plasmoid.configuration
        function onProcessVisibilityChanged() {
            updateProcessVisibility()
        }
    }

    Connections {
        target: root.opencode
        function onHasUsageChanged() {
            root.updateWidgetStatus()
        }
    }

    Connections {
        target: Plasmoid.configuration
        function onCredentialsPathChanged() {
            // A run already in flight carries the old folder in its source
            // name, so drop it before it can land on top of the new account.
            usageRunner.connectedSources = []
            root.usageRunInFlight = false
            usageRunWatchdog.stop()

            root.accountEmail = ""
            root.claudeAuthMethod = ""
            root.claudeAuthFingerprint = ""
            root.claudeAccountId = ""
            root.stopReloginWatch()
            root.wasSignedIn = false
            root.claudeSettled = false
            root.claudeUsageData = false
            root.usageUnsafe = false
            root.alertedThresholds = ({})
            root.planName = ""
            root.sessionUsagePercent = 0
            root.weeklyUsagePercent = 0
            root.modelUsage = []
            root.modelLimits = []
            root.sessionActive = false
            root.sessionIdle = false
            root.weeklyActive = false
            root.sessionSeverity = ""
            root.weeklySeverity = ""
            root.usageSamples = []
            root.tokenStats = []
            // An instance with its own account keeps its own row; whatever it
            // holds belongs to the previous account.
            dropConfigCache()
            root.lastSavedCache = ""
            if (root.cacheStore && root.configuredClaudePath) root.cacheStore.remove(root.cacheKey)
            loadCache()

            refresh()
            refreshTokenStats()
        }
    }

    // --- Claude config location ------------------------------------------
    // The "Claude config folder" setting (credentialsPath, its name from
    // when it pointed at the credentials file). Empty keeps Claude Code's
    // own choice, $CLAUDE_CONFIG_DIR included. A path to a file (an old
    // ".../.credentials.json" value) stands for its folder. The widget never
    // reads Claude Code's sign-in files: the folder is only handed to the
    // claude processes it runs and used for the token stats.
    readonly property string configuredClaudePath: (Plasmoid.configuration.credentialsPath || "").trim()
        .replace(/\/*\.credentials\.json$/, "").replace(/(.)\/+$/, "$1")

    // Shell-quotes a user-supplied path. A leading ~ is expanded here because
    // single quotes would otherwise hand it to cat literally.
    function shQuotePath(p) {
        var quoted = function(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }
        if (p === "~") return "\"$HOME\""
        if (p.indexOf("~/") === 0) return "\"$HOME\"" + quoted(p.substring(1))
        return quoted(p)
    }

    // The "Proxy" setting, for the widget's own requests (usage, service
    // status, update checks). The command text only changes with the
    // setting, so it stays a constant executable source. Claude Code only
    // takes an http(s) proxy (HTTPS_PROXY), so a SOCKS proxy applies to the
    // curl requests only.
    readonly property string proxyUrl: (Plasmoid.configuration.proxyUrl || "").trim()
    readonly property bool proxyIsHttp: /^https?:\/\//i.test(root.proxyUrl)

    function shQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    function curlProxyArg() {
        return root.proxyUrl ? " --proxy " + shQuote(root.proxyUrl) : ""
    }

    function claudeDirExpr() {
        var p = root.configuredClaudePath
        if (!p) return "\"${CLAUDE_CONFIG_DIR:-$HOME/.claude}\""
        if (/\.json$/i.test(p)) {
            var cut = p.lastIndexOf("/")
            return shQuotePath(cut > 0 ? p.substring(0, cut) : (cut === 0 ? "/" : "."))
        }
        return shQuotePath(p.replace(/\/+$/, ""))
    }

    // Assignment prefix so child processes (claude, find) see the same folder.
    // Only emitted when configured, so the default command stays byte-identical.
    function claudeDirEnvPrefix() {
        return root.configuredClaudePath
            ? "env CLAUDE_CONFIG_DIR=" + claudeDirExpr() + " " : ""
    }

    // The usage runner's commands. Each is a constant string per setting
    // (folder, proxy): poll, force, auth and which per configuration, as
    // every distinct executable command stays in plasmashell's memory.
    readonly property string usageScriptPath: Qt.resolvedUrl("../scripts/usage_report.sh").toString().replace("file://", "")
    readonly property string usageCmdPrefix: claudeDirEnvPrefix()
        + (root.proxyIsHttp ? "env HTTPS_PROXY=" + shQuote(root.proxyUrl) + " HTTP_PROXY=" + shQuote(root.proxyUrl) + " " : "")
        + "sh " + shQuote(root.usageScriptPath)
    readonly property string usagePollCmd: root.usageCmdPrefix + " poll"
    readonly property string usageForceCmd: root.usageCmdPrefix + " force"
    readonly property string usageAuthCmd: root.usageCmdPrefix + " auth"
    readonly property string usageWhichCmd: root.usageCmdPrefix + " which"

    // Every instance pointed at its own account keeps its own cache, so usage,
    // plan and trend history never leak between accounts. The default instance
    // keeps the original file.
    readonly property string cacheFileExpr: root.configuredClaudePath
        ? "\"$HOME/.local/share/claude-usage-cache-" + Plasmoid.id + ".json\""
        : "$HOME/.local/share/claude-usage-cache.json"

    // Usage runner -- usage_report.sh asks Claude Code itself (`claude -p
    // "/usage"`) and prints the line protocol usageparse.js reads. One-shot:
    // its own DataSource with interval 0, connected per run and dropped in
    // onNewData, never bound to state (#32). usageRunInFlight keeps it to one
    // run at a time; the watchdog clears it should a run never report back
    // (the script gives up after about 2.5 minutes).
    Plasma5Support.DataSource {
        id: usageRunner
        engine: "executable"
        interval: 0
        connectedSources: []

        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            root.usageRunInFlight = false
            root.usageRunEndedAt = Date.now()
            usageRunWatchdog.stop()
            root.handleUsageRun(data["stdout"] || "", data["exit code"])
        }
    }

    Timer {
        id: usageRunWatchdog
        // Longer than the script can take (its own timeouts add up to about
        // 170 s), so a run is never given up on while it still works; the
        // flock makes a run started after this wait for the old one.
        interval: 240000
        repeat: false
        onTriggered: {
            console.log("Claude Usage: usage run did not report back, allowing a new one")
            usageRunner.connectedSources = []
            root.usageRunInFlight = false
            root.usageRunEndedAt = Date.now()
            root.claudeSettled = true
            root.isLoading = false
        }
    }

    // Version detection
    property string claudeVersion: ""

    Plasma5Support.DataSource {
        id: versionReader
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            var stdout = (data["stdout"] || "").trim()
            disconnectSource(sourceName)
            var match = stdout.match(/^(\d+\.\d+\.\d+)/)
            if (match) {
                root.claudeVersion = match[1]
                console.log("Claude Usage: Detected version:", root.claudeVersion)
                refreshInstallations()
            }
        }
    }

    // Update check timer
    Timer {
        id: updateCheckTimer
        interval: 21600000
        running: Plasmoid.configuration.enableUpdateCheck !== false
        repeat: true
        onTriggered: checkForUpdate()
        onRunningChanged: if (running) checkForUpdate()
    }

    // Token stats reader (pure QML, no python)
    Plasma5Support.DataSource {
        id: tokenStatsReader
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            var stdout = (data["stdout"] || "").trim()
            disconnectSource(sourceName)
            if (stdout.length < 2) return
            try {
                root.tokenStats = parseTokenStatsOutput(stdout)
            } catch (e) {
                console.log("Claude Usage: token stats parse error:", e)
            }
        }
    }

    function parseTokenStatsOutput(raw) {
        var lines = raw.split("\n")
        var models = {}
        for (var i = 0; i < lines.length; i++) {
            var parts = lines[i].split("|")
            if (parts.length < 5) continue
            var model = parts[0]
            // <synthetic> is the local /usage command; OpenCode's claude-agent
            // provider writes its own provider/model[#variant] names into
            // ~/.claude/projects and has its own stats source (avoid double count).
            if (model === "" || model === "<synthetic>") continue
            if (model.indexOf("#") !== -1 || /^(opencode(-[^/]+)?|claude-agent)\//.test(model)) continue
            if (!models[model]) models[model] = { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 }
            models[model].input += parseInt(parts[1]) || 0
            models[model].output += parseInt(parts[2]) || 0
            models[model].cacheRead += parseInt(parts[3]) || 0
            models[model].cacheWrite += parseInt(parts[4]) || 0
        }
        var stats = []
        for (var m in models) {
            var u = models[m]
            stats.push({
                model: m,
                name: prettyModelName(m),
                input: u.input,
                total: u.input + u.output + u.cacheRead + u.cacheWrite,
                output: u.output
            })
        }
        return sortModels(stats, "model")
    }

    Timer {
        id: tokenStatsTimer
        interval: 900000
        running: true
        repeat: true
        onTriggered: refreshTokenStats()
    }

    Timer {
        id: clockTimer
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.nowTick = Date.now()
    }

    // Installations reader
    Plasma5Support.DataSource {
        id: installsReader
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            var stdout = (data["stdout"] || "").trim()
            disconnectSource(sourceName)
            var found = []
            if (root.claudeVersion !== "") {
                found.push({ name: "CLI", version: root.claudeVersion })
            }
            if (stdout.length > 0) {
                var lines = stdout.split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var parts = lines[i].split("|")
                    if (parts.length === 2 && parts[1]) {
                        found.push({ name: parts[0], version: parts[1] })
                    }
                }
            }
            root.installations = found
        }
    }

    function refreshInstallations() {
        installsReader.connectSource("bash -c 'for p in \"VS Code:.vscode\" \"Cursor:.cursor\" \"Windsurf:.windsurf\"; do n=\"${p%%:*}\"; d=\"$HOME/${p#*:}/extensions\"; v=$(ls -d \"$d\"/anthropic.claude-code-* 2>/dev/null | sed -e \"s/.*claude-code-//\" -e \"s/-[a-z].*//\" | sort -V | tail -n1); [ -n \"$v\" ] && printf \"%s|%s\\n\" \"$n\" \"$v\"; done; true'")
    }

    // Desktop notifications
    Plasma5Support.DataSource {
        id: notifier
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) { disconnectSource(sourceName) }
    }

    function sendNotification(title, body) {
        if (Plasmoid.configuration.enableNotifications === false) return
        var esc = function(s) { return String(s).replace(/'/g, "'\\''") }
        notifier.connectSource("notify-send -a 'AI Usage' -i claude-usage-widget '" + esc(title) + "' '" + esc(body) + "'")
    }

    function refreshTokenStats() {
        // Log timestamps are UTC, so "today" is the UTC date too.
        var today = new Date().toISOString().substring(0, 10)
        var script = "bash -c 'find \"${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects\" -name \"*.jsonl\" -mtime -2 -printf \"%T@ %p\\n\" 2>/dev/null | sort -rn | head -50 | cut -d\" \" -f2- | while read f; do grep -F '\\''\"timestamp\":\"" + today + "'\\'' \"$f\" 2>/dev/null | grep -o '\\''\"model\":\"[^\"]*\".*\"input_tokens\":[0-9]*.*\"output_tokens\":[0-9]*'\\''; done | sed -E '\\''s/.*\"model\":\"([^\"]*)\".*\"input_tokens\":([0-9]+).*\"output_tokens\":([0-9]+).*/\\1|\\2|\\3|0|0/'\\'' 2>/dev/null; true'"
        tokenStatsReader.connectSource(claudeDirEnvPrefix() + script)
    }

    // Terminal launcher
    Plasma5Support.DataSource {
        id: claudeLauncher
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            console.log("Claude Usage: Terminal launched")
        }
    }

    function launchInTerminal(cmd) {
        claudeLauncher.connectSource(claudeDirEnvPrefix() + "bash -c 'cd $HOME && if command -v konsole >/dev/null; then konsole --hold -e env -u CLAUDECODE bash -lc \"" + cmd + "\"; elif command -v gnome-terminal >/dev/null; then gnome-terminal -- env -u CLAUDECODE bash -lc \"" + cmd + "; exec bash\"; elif command -v xfce4-terminal >/dev/null; then xfce4-terminal --hold -e \"env -u CLAUDECODE bash -lc \\\"" + cmd + "\\\"\"; elif command -v xterm >/dev/null; then xterm -hold -e env -u CLAUDECODE bash -lc \"" + cmd + "\"; fi &'")
    }

    // "Reload session": sign in to Claude Code again without logging out first
    // (closing the terminal early leaves the current sign-in intact). Each
    // click clears the baseline and waits for a fresh auth status (up to 5 s)
    // before opening the terminal once; the watcher above then refreshes on
    // each sign-in change and runs a forced report, so auth status/plan and
    // usage are re-read instead of the shared cache.
    function reloadSession() {
        if (!root.canReloadSession || root.reloadSessionDisabled) return
        root.reloginBaseline = ""
        root.reloginBaselineSet = false
        root.reloginTerminalPending = true
        reloginOpenTimer.restart()
        root.reloginWatchActive = true
        reloginWatchTimer.restart()
    }

    function openReloginTerminal() {
        if (!root.reloginWatchActive || !root.reloginTerminalPending) return
        root.reloginTerminalPending = false
        reloginOpenTimer.stop()
        root.reloginOpenLocked = true
        reloginOpenLockTimer.restart()
        root.launchInTerminal("claude auth login")
    }

    function stopReloginWatch() {
        reloginWatchTimer.stop()
        reloginOpenTimer.stop()
        reloginOpenLockTimer.stop()
        root.reloginWatchActive = false
        root.reloginBaseline = ""
        root.reloginBaselineSet = false
        root.reloginTerminalPending = false
        root.reloginOpenLocked = false
    }

    // Usage comes from Claude Code (usage_report.sh), or from a custom
    // endpoint with an API key.
    function loadUsage(force) {
        root.isLoading = true
        var configBaseUrl = (Plasmoid.configuration.baseUrl || "").trim()
        // While signed out the message stays until a sign-in turns up, instead
        // of blinking at every poll.
        if (configBaseUrl || !root.signedOut) root.errorMsg = ""
        if (configBaseUrl) {
            markSignedIn()
            root.baseUrl = configBaseUrl.replace(/\/$/, "")
            root.apiKey = (Plasmoid.configuration.apiKey || "").trim()
            root.planName = "API Key"
            console.log("Claude Usage: Using configured base URL:", root.baseUrl)
            if (root.apiKey) {
                fetchUsageFromApi(force)
            } else {
                root.errorMsg = "API key not configured"
                root.claudeSettled = true
                root.isLoading = false
            }
        } else {
            root.baseUrl = ""
            root.apiKey = ""
            runUsageReport(force)
        }
    }

    function runUsageReport(force) {
        if (root.usageRunInFlight) {
            console.log("Claude Usage: usage run already in flight, skipping")
            return
        }
        if (root.usageUnsafe && !force) {
            root.isLoading = false
            return
        }
        var now = Date.now()
        if (!force && root.lastFetchTime > 0 && (now - root.lastFetchTime) < root.minFetchIntervalMs) {
            console.log("Claude Usage: Skipping fetch, too soon since last request")
            root.isLoading = false
            return
        }
        root.lastFetchTime = now
        root.usageRunInFlight = true
        usageRunWatchdog.restart()
        if (root.proxyUrl && !root.proxyIsHttp && !root.socksProxyNoted) {
            root.socksProxyNoted = true
            console.log("Claude Usage: Claude Code takes only an http(s) proxy; the proxy setting is not used for the usage")
        }
        usageRunner.connectSource(force ? root.usageForceCmd : root.usagePollCmd)
    }
    property bool socksProxyNoted: false

    // One usage_report.sh run: states from usageparse.interpretRun()
    function handleUsageRun(stdout, exitCode) {
        root.claudeSettled = true
        root.isLoading = false
        var run = UsageParse.parseRunnerOutput(stdout)
        var r = UsageParse.interpretRun(run, Date.now())
        if (run.hooks > 0) console.log("Claude Usage: hook events ran during the usage run:", run.hooks)

        if (r.account && r.account.loggedIn) {
            // An empty plan must not wipe a known one for the same account;
            // clear it only when a different account answers.
            if (root.claudeAccountId !== "" && root.claudeAccountId !== r.account.email)
                root.planName = ""
            root.claudeAccountId = r.account.email
            root.accountEmail = r.account.email
            if (r.account.plan !== "") root.planName = r.account.plan
            root.claudeAuthMethod = r.account.authMethod
            root.claudeAuthFingerprint = run.auth && run.auth.data
                ? UsageParse.authFingerprint(run.auth.data) : ""
        }
        if (r.state !== "nocli" && (!root.cliChecked || root.claudeCliMissing)) {
            Qt.callLater(function() {
                root.cliChecked = true
                root.claudeCliMissing = false
            })
        }

        switch (r.state) {
        case "ok":
            markSignedIn()
            root.usageUnsafe = false
            applyUsage(r.usage)
            console.log("Claude Usage: usage report" + (r.cached ? " (shared, " + run.status.age + " s old)" : "")
                + " - session:", root.sessionIdle ? "not started" : root.sessionUsagePercent, "weekly:", root.weeklyUsagePercent)
            break
        case "nocli":
            console.log("Claude Usage: Claude Code not found")
            // Feeds cliChecker's sources, which this handler does not belong to;
            // still after the delivery, like everywhere else.
            Qt.callLater(function() {
                root.cliChecked = true
                root.claudeCliMissing = true
            })
            markSignedOut("", false)
            break
        case "signedout":
            if (!root.signedOut) console.log("Claude Usage: Claude Code is not signed in" + (r.reason ? " (" + r.reason + ")" : ""))
            // Tell the user once, when a sign-in that worked ends
            markSignedOut(r.reason, root.wasSignedIn)
            break
        case "busy":
            console.log("Claude Usage: another widget's usage run took too long, trying again later")
            root.lastFetchTime = 0
            break
        case "unsafe":
            console.log("Claude Usage: STOPPED polling, the /usage run was not free:", r.reason)
            root.usageUnsafe = true
            markSignedIn()
            setUsageError(i18n.tr("Claude Code's /usage output changed. Update the widget."))
            break
        case "tooold":
            console.log("Claude Usage: Claude Code gave no usage report:", r.reason)
            markSignedIn()
            setUsageError(i18n.tr("Claude Code is too old to report usage. Run claude update."))
            break
        case "notsubscription":
            console.log("Claude Usage: Claude Code is not signed in with a Claude subscription:", r.account ? r.account.authMethod : "")
            markSignedIn()
            root.claudeUsageData = false
            setUsageError(i18n.tr("Usage needs a Claude subscription sign-in in Claude Code"))
            break
        case "tokenerror":
            console.log("Claude Usage: Claude Code could not fetch the usage (" + (r.reason || "authentication") + "), re-login needed")
            markSignedIn()
            root.hasTokenError = true
            root.hasRateLimitError = false
            root.hasNetworkError = false
            root.errorMsg = ""
            break
        case "ratelimited":
            markSignedIn()
            root.hasNetworkError = false
            root.rateLimitRetryMs = 0
            root.rateLimitRetryCount++
            console.log("Claude Usage: usage rate limited (retry #" + root.rateLimitRetryCount + ", waiting: " + root.rateLimitBackoffMs / 1000 + "s)")
            root.hasRateLimitError = true
            root.lastFetchTime = 0
            root.errorMsg = ""
            break
        default: // network, unavailable
            console.log("Claude Usage: no usage this time (" + r.state + (r.reason ? ", " + r.reason : "")
                + ", exit " + r.exit + "), keeping cached data")
            if (r.account && r.account.loggedIn) markSignedIn()
            root.hasNetworkError = true
            root.errorMsg = ""
            root.lastFetchTime = 0
            break
        }
    }

    // An error that replaces the metrics (errorMsg), other states cleared
    function setUsageError(msg) {
        root.hasTokenError = false
        root.hasRateLimitError = false
        root.hasNetworkError = false
        root.errorMsg = msg
    }

    // Custom endpoint: the old usage API shape, fetched with the API key
    function fetchUsageFromApi(force) {
        var now = Date.now()
        if (!force && root.lastFetchTime > 0 && (now - root.lastFetchTime) < root.minFetchIntervalMs) {
            console.log("Claude Usage: Skipping fetch, too soon since last request")
            root.isLoading = false
            return
        }
        root.lastFetchTime = now

        var url = root.baseUrl + "/api/oauth/usage"
        var xhr = new XMLHttpRequest()
        var handled = false
        var finish = function(status, text, retryAfter) {
            if (handled) return
            handled = true
            handleUsageResponse(status, text, retryAfter)
        }
        xhr.open("GET", url)
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.setRequestHeader("anthropic-beta", "oauth-2025-04-20")
        xhr.setRequestHeader("x-api-key", root.apiKey)
        xhr.timeout = 30000

        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                var retryAfter = parseInt(xhr.getResponseHeader("retry-after") || "0")
                finish(xhr.status, xhr.responseText, retryAfter)
            }
        }
        xhr.ontimeout = function() { finish(0, "", 0) }

        xhr.send()
    }

    // The normalised usage (usageparse.js) of either source
    function applyUsage(u) {
        root.claudeUsageData = true
        root.sessionUsagePercent = u.session
        root.weeklyUsagePercent = u.weekly
        root.sessionIdle = !u.sessionKnown
        root.sessionActive = u.sessionActive
        root.weeklyActive = u.weeklyActive
        root.sessionSeverity = u.sessionSeverity
        root.weeklySeverity = u.weeklySeverity
        root.modelLimits = u.modelLimits
        root.modelUsage = sortModels(u.modelUsage.map(function(m) {
            return { key: m.key, name: modelDisplayName(m.key), percent: m.percent }
        }), "key")
        root.hasSonnetData = u.hasSonnet
        root.hasOpusData = u.hasOpus
        root.sonnetWeeklyPercent = u.sonnet
        root.opusWeeklyPercent = u.opus

        // Extra usage (paid overage budget)
        root.extraEnabled = u.extra.enabled
        root.extraUnlimited = u.extra.unlimited
        root.extraUsedCents = u.extra.usedCents
        root.extraLimitCents = u.extra.limitCents
        root.extraCurrency = u.extra.currency
        root.extraDecimals = u.extra.decimals
        root.extraDisabledReason = u.extra.disabledReason

        // A missing window has no reset: no countdown and no time marker
        if (u.sessionResetsAt > 0) {
            root.sessionResetTime = new Date(u.sessionResetsAt)
            root.sessionReset = Qt.formatTime(root.sessionResetTime, "hh:mm")
        } else if (!u.sessionKnown) {
            root.sessionResetTime = null
            root.sessionReset = ""
        }
        if (u.weeklyResetsAt > 0) {
            root.weeklyResetTime = new Date(u.weeklyResetsAt)
            root.weeklyReset = Qt.formatDateTime(root.weeklyResetTime, "MMM d, hh:mm")
        } else if (!u.weeklyKnown) {
            // No weekly row (e.g. limits: []): no stale reset from before
            root.weeklyResetTime = null
            root.weeklyReset = ""
        }

        root.lastUpdate = Qt.formatTime(new Date(), "hh:mm:ss")
        root.lastSuccessTime = Date.now()
        root.isStale = false
        root.errorMsg = ""
        root.hasTokenError = false
        root.hasRateLimitError = false
        root.hasNetworkError = false
        root.rateLimitRetryCount = 0
        root.rateLimitRetryMs = 0

        // Trend history
        var samples = root.usageSamples.slice()
        var nowTs = Date.now()
        if (samples.length === 0 || nowTs - samples[samples.length - 1].t >= 900000) {
            samples.push({ t: nowTs, session: root.sessionUsagePercent, weekly: root.weeklyUsagePercent })
        }
        root.usageSamples = samples.filter(function(s) { return nowTs - s.t < 604800000 })

        root.nowTick = Date.now()
        checkAlerts()
        saveCache()
    }

    function handleUsageResponse(status, responseText, retryAfterSec) {
        root.claudeSettled = true
        root.isLoading = false

        if (status === 200) {
            try {
                applyUsage(UsageParse.parseOauthUsage(JSON.parse(responseText)))
                console.log("Claude Usage: API success - session:", root.sessionUsagePercent, "weekly:", root.weeklyUsagePercent)
            } catch (e) {
                console.log("Claude Usage: JSON parse error:", e)
                root.errorMsg = "Parse error"
            }
        } else if (status === 401) {
            root.hasNetworkError = false
            root.errorMsg = i18n.tr("Invalid API key")
            console.log("Claude Usage: 401 Unauthorized - invalid API key")
        } else if (status === 403) {
            root.hasNetworkError = false
            console.log("Claude Usage: 403 Permission error")
            root.hasTokenError = true
            root.hasRateLimitError = false
            root.rateLimitRetryCount = 0
            root.errorMsg = ""
        } else if (status === 404) {
            root.hasNetworkError = false
            root.errorMsg = i18n.tr("Endpoint not found")
            console.log("Claude Usage: 404 Not Found")
        } else if (status === 429) {
            root.hasNetworkError = false
            if (retryAfterSec > 0) {
                root.rateLimitRetryMs = retryAfterSec * 1000
            }
            root.rateLimitRetryCount++
            console.log("Claude Usage: 429 Rate limited (retry #" + root.rateLimitRetryCount + ", retry-after: " + retryAfterSec + "s, waiting: " + root.rateLimitBackoffMs/1000 + "s)")
            root.hasRateLimitError = true
            root.lastFetchTime = 0
            root.errorMsg = ""
        } else if (status === 0) {
            console.log("Claude Usage: Network error, keeping cached data")
            root.hasNetworkError = true
            root.errorMsg = ""
            root.lastFetchTime = 0
        } else {
            root.errorMsg = i18n.tr("API error") + " (" + status + ")"
            console.log("Claude Usage: API error:", status)
        }
    }

    // The Refresh button: a fresh run, also after the fail-safe stopped polling
    function refresh() {
        root.claudeSettled = false
        root.hasTokenError = false
        root.hasRateLimitError = false
        root.hasNetworkError = false
        root.rateLimitRetryCount = 0
        root.rateLimitRetryMs = 0
        root.lastFetchTime = 0
        loadUsage(true)
        root.refreshTokenStats()
        root.opencode.poll(true)
        root.opencode.refreshTokenStats()
    }

    // Compact representation (panel)
    readonly property bool isVerticalLayout: Plasmoid.configuration.panelLayout === "vertical"
    readonly property string effectivePanelStyle: {
        var s = Plasmoid.configuration.panelStyle || "ring"
        return s === "circular" ? "ring" : s
    }
    readonly property bool useTimeAware: Plasmoid.configuration.useTimeAwareColors !== false

    // Metrics scale as a fraction. 100% leaves every size exactly as it was;
    // both representations derive their sizes from this single value.
    readonly property real metricsScale: Math.max(100, Math.min(Plasmoid.configuration.metricsScale || 100, 300)) / 100
    readonly property int classicBarHeight: Math.round(10 * metricsScale)

    // Hidden through opacity and enabled, not visible: libplasma sets the
    // representations visible from C++ (e.g. after a resize), which would
    // override a visible binding until desktopHidden changes again.
    compactRepresentation: CompactView {
        opacity: root.desktopHidden ? 0 : 1
        enabled: !root.desktopHidden
    }

    // Full representation (popup) - switchable between classic and card
    readonly property bool useCardPopup: (Plasmoid.configuration.popupStyle || "card") === "card"

    fullRepresentation: Item {
        id: fullRepItem
        opacity: root.desktopHidden ? 0 : 1
        enabled: !root.desktopHidden

        // Applies to both popup styles.
        readonly property bool scrollable: Plasmoid.configuration.scrollableContent === true

        property var classicCardOrder: []

        function parseClassicCardOrder() {
            classicCardOrder = UsageParse.cardOrder(Plasmoid.configuration.cardOrder)
        }

        Component.onCompleted: parseClassicCardOrder()
        Connections {
            target: Plasmoid.configuration
            function onCardOrderChanged() { fullRepItem.parseClassicCardOrder() }
        }

        property var classicCardComponents: ({
            "usage": classicUsageComp,
            "extra": classicExtraComp,
            "tokens": classicTokensComp,
            "opencode": classicOpencodeComp,
            "trend": classicTrendComp,
            "installations": classicInstallationsComp,
            "links": classicLinksComp
        })

        function classicCardVisible(id) {
            if (id === "usage") return root.claudeMeterShown
            if (id === "extra") return root.extraVisible
            if (id === "tokens") return root.hasTokenStats
            if (id === "opencode") return root.opencodeHasUsage
            if (id === "trend") return root.hasTrend
            if (id === "installations") return root.installationGroups.length > 0
            if (id === "links") return root.parsedQuickLinks.length > 0
            return true
        }

        property real targetWidth: root.useCardPopup
            ? (cardLoader.item ? cardLoader.item.Layout.preferredWidth : Kirigami.Units.gridUnit * 17)
            : Kirigami.Units.gridUnit * 16
        property real targetHeight: root.useCardPopup
            ? (cardLoader.item ? cardLoader.item.Layout.preferredHeight : Kirigami.Units.gridUnit * 20)
            : classicColumn.implicitHeight + Kirigami.Units.largeSpacing * 2

        // Right after a style switch, pin the minimum to the target as well
        // as the maximum below. An existing popup is restored at its
        // remembered size constrained into [minimum, maximum]; preferredWidth
        // applies only when the popup is first created. After a style switch
        // the remembered size belongs to the other style, so lowering the
        // maximum alone can shrink the popup but can never grow it, and it
        // settles on the minimum instead of the target. Collapsing the range
        // to a single value for the duration leaves no room to settle short.
        //
        // A scrollable popup is sized by the user, so content changes never
        // clamp its height: while providers are still loading the target is
        // small, and the popup would shrink for good (Plasma saves the size).
        // In the panel its minimum is also floored, so that an already saved
        // tiny size recovers and the cards stay visible.
        Layout.minimumWidth: styleSwitchPin.running ? targetWidth : (root.useCardPopup
            ? (cardLoader.item ? cardLoader.item.Layout.minimumWidth : Kirigami.Units.gridUnit * 16)
            : Kirigami.Units.gridUnit * 14)
        Layout.minimumHeight: styleSwitchPin.running ? targetHeight
            : (fullRepItem.scrollable && root.isOnPanel) ? Math.min(targetHeight, Kirigami.Units.gridUnit * 16)
            : root.useCardPopup
                ? (cardLoader.item ? cardLoader.item.Layout.minimumHeight : Kirigami.Units.gridUnit * 16)
                : fullRepItem.scrollable ? Kirigami.Units.gridUnit * 4 : Math.min(classicColumn.implicitHeight + Kirigami.Units.largeSpacing * 2, Kirigami.Units.gridUnit * 24)
        Layout.preferredWidth: targetWidth
        Layout.preferredHeight: targetHeight
        Layout.maximumWidth: resizeForcer.running ? targetWidth : -1
        Layout.maximumHeight: styleSwitchPin.running || (resizeForcer.running && !fullRepItem.scrollable) ? targetHeight : -1

        onTargetWidthChanged: resizeForcer.restart()
        onTargetHeightChanged: resizeForcer.restart()

        Timer {
            id: resizeForcer
            interval: 150
        }

        // The minimum is pinned only right after a style switch; ordinary
        // content changes keep the max-only clamp (none for the height of a
        // scrollable popup) so a manually resized popup is never grown back
        // to the full target.
        Timer {
            id: styleSwitchPin
            interval: 150
        }
        Connections {
            target: root
            function onUseCardPopupChanged() {
                styleSwitchPin.restart()
                resizeForcer.restart()
            }
        }

        Loader {
            id: cardLoader
            anchors.fill: parent
            anchors.margins: root.useCustomBackground ? Kirigami.Units.mediumSpacing : 0
            active: root.useCardPopup
            source: "FullView.qml"
        }

        Component {
            id: classicUsageComp
            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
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

                ColumnLayout {
                    visible: Plasmoid.configuration.showSession !== false
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents.Label {
                            text: i18n.tr("Session (5hr)") + (root.sessionActive ? " ●" : "")
                            font.bold: true
                        }
                        Item { Layout.fillWidth: true }
                        PlasmaComponents.Label {
                            text: Math.round(root.shown(root.sessionUsagePercent)) + "%"
                            color: root.getUsageColor(root.sessionUsagePercent, root.useTimeAware ? root.sessionTimePct : undefined, root.sessionSeverity)
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: root.classicBarHeight
                        radius: root.classicBarHeight / 2
                        color: Kirigami.Theme.backgroundColor
                        border.color: Kirigami.Theme.disabledTextColor
                        border.width: 1
                        Rectangle {
                            width: parent.width * Math.min(root.shown(root.sessionUsagePercent) / 100, 1)
                            height: parent.height
                            radius: root.classicBarHeight / 2
                            color: root.getUsageColor(root.sessionUsagePercent, root.useTimeAware ? root.sessionTimePct : undefined, root.sessionSeverity)
                        }
                        Rectangle {
                            visible: root.useTimeAware && root.sessionTimePct >= 0
                            x: parent.width * Math.min(root.shownTime(root.sessionTimePct) / 100, 1) - width / 2
                            y: -Math.round(2 * root.metricsScale)
                            width: Math.max(2, Math.round(2 * root.metricsScale))
                            height: parent.height + Math.round(4 * root.metricsScale)
                            color: Kirigami.Theme.textColor
                            opacity: 0.6
                        }
                    }

                    PlasmaComponents.Label {
                        visible: root.sessionReset !== "" || root.sessionIdle
                        text: root.sessionReset === "" ? i18n.tr("Not started")
                            : i18n.tr("Resets at:") + " " + root.sessionReset + (root.sessionResetTime ? " (" + formatTimeRemaining(root.sessionResetTime) + ")" : "")
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.disabledTextColor
                    }
                }

                ColumnLayout {
                    visible: Plasmoid.configuration.showWeekly !== false
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents.Label {
                            text: i18n.tr("Weekly (7day)") + (root.weeklyActive ? " ●" : "")
                            font.bold: true
                        }
                        Item { Layout.fillWidth: true }
                        PlasmaComponents.Label {
                            text: Math.round(root.shown(root.weeklyUsagePercent)) + "%"
                            color: root.getUsageColor(root.weeklyUsagePercent, root.useTimeAware ? root.weeklyTimePct : undefined, root.weeklySeverity)
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: root.classicBarHeight
                        radius: root.classicBarHeight / 2
                        color: Kirigami.Theme.backgroundColor
                        border.color: Kirigami.Theme.disabledTextColor
                        border.width: 1
                        Rectangle {
                            width: parent.width * Math.min(root.shown(root.weeklyUsagePercent) / 100, 1)
                            height: parent.height
                            radius: root.classicBarHeight / 2
                            color: root.getUsageColor(root.weeklyUsagePercent, root.useTimeAware ? root.weeklyTimePct : undefined, root.weeklySeverity)
                        }
                        Rectangle {
                            visible: root.useTimeAware && root.weeklyTimePct >= 0
                            x: parent.width * Math.min(root.shownTime(root.weeklyTimePct) / 100, 1) - width / 2
                            y: -Math.round(2 * root.metricsScale)
                            width: Math.max(2, Math.round(2 * root.metricsScale))
                            height: parent.height + Math.round(4 * root.metricsScale)
                            color: Kirigami.Theme.textColor
                            opacity: 0.6
                        }
                    }

                    PlasmaComponents.Label {
                        visible: root.weeklyReset !== ""
                        text: i18n.tr("Resets:") + " " + root.weeklyReset + (root.weeklyResetTime ? " (" + formatTimeRemaining(root.weeklyResetTime) + ")" : "")
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.disabledTextColor
                    }
                }

                ColumnLayout {
                    visible: root.dailyTarget !== null
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents.Label {
                            text: i18n.tr("Today")
                            font.bold: true
                        }
                        Item { Layout.fillWidth: true }
                        PlasmaComponents.Label {
                            text: root.dailyTargetText
                            color: root.dailyTargetColor
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: root.classicBarHeight
                        radius: root.classicBarHeight / 2
                        color: Kirigami.Theme.backgroundColor
                        border.color: Kirigami.Theme.disabledTextColor
                        border.width: 1
                        Rectangle {
                            width: parent.width * Math.min(root.dailyTargetShown / 100, 1)
                            height: parent.height
                            radius: root.classicBarHeight / 2
                            color: root.dailyTargetColor
                        }
                    }

                    PlasmaComponents.Label {
                        text: root.dailyTarget ? i18n.tr("Left today (weekly limit):") + " " + Math.round(root.dailyTarget.leftToday) + "%" : ""
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.disabledTextColor
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                    }

                    PlasmaComponents.Label {
                        text: !root.dailyTarget ? ""
                            : i18n.tr("Weekly target by end of today:") + " " + Math.round(root.dailyTarget.target) + "% ("
                                + i18n.tr(root.showRemaining ? "left" : "used") + " "
                                + Math.round(root.shown(root.dailyTarget.weeklyUsed)) + "%)"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.disabledTextColor
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                    }

                    PlasmaComponents.Label {
                        visible: root.dailyTarget !== null && root.dailyTarget.since !== null
                        text: visible ? i18n.tr("Counted from:") + " " + Qt.formatTime(new Date(root.dailyTarget.since), "hh:mm") : ""
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.disabledTextColor
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                    }

                    PlasmaComponents.Label {
                        text: root.dailyTarget ? i18n.tr("Workdays left:") + " " + root.dailyTarget.workdaysLeft : ""
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.disabledTextColor
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                    }
                }
                Repeater {
                    model: root.modelLimits

                    ColumnLayout {
                        required property var modelData
                        visible: root.isModelShownInPanel(modelData.label)
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        RowLayout {
                            Layout.fillWidth: true
                            PlasmaComponents.Label {
                                text: modelData.label + (modelData.isActive ? " ●" : "")
                                font.bold: true
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                            }
                            PlasmaComponents.Label {
                                text: Math.round(root.shown(modelData.percent)) + "%"
                                color: root.getUsageColor(modelData.percent, root.useTimeAware ? root.weeklyTimePct : undefined, modelData.severity)
                                font.bold: true
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: root.classicBarHeight
                            radius: root.classicBarHeight / 2
                            color: Kirigami.Theme.backgroundColor
                            border.color: Kirigami.Theme.disabledTextColor
                            border.width: 1
                            Rectangle {
                                width: parent.width * Math.min(root.shown(modelData.percent) / 100, 1)
                                height: parent.height
                                radius: root.classicBarHeight / 2
                                color: root.getUsageColor(modelData.percent, root.useTimeAware ? root.weeklyTimePct : undefined, modelData.severity)
                            }
                            Rectangle {
                                visible: root.useTimeAware && root.weeklyTimePct >= 0
                                x: parent.width * Math.min(root.shownTime(root.weeklyTimePct) / 100, 1) - width / 2
                                y: -Math.round(2 * root.metricsScale)
                                width: Math.max(2, Math.round(2 * root.metricsScale))
                                height: parent.height + Math.round(4 * root.metricsScale)
                                color: Kirigami.Theme.textColor
                                opacity: 0.6
                            }
                        }

                        PlasmaComponents.Label {
                            property string resetNote: root.limitResetNote(modelData)
                            visible: resetNote !== ""
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            wrapMode: Text.WordWrap
                            text: i18n.tr("Resets:") + " " + resetNote
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.disabledTextColor
                        }
                    }
                }


            }
        }

        Component {
            id: classicExtraComp
            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    text: i18n.tr("Extra Usage")
                    font.bold: true
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }

                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents.Label {
                        text: root.formatMoney(root.extraUsedCents) + " / " + root.extraLimitText + " " + i18n.tr("spent")
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    }
                    Item { Layout.fillWidth: true }
                    PlasmaComponents.Label {
                        visible: !root.extraUnlimited
                        text: Math.round(root.extraPercent) + "%"
                        font.bold: true
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: root.getUsageColor(root.extraPercent)
                    }
                }

                Rectangle {
                    visible: !root.extraUnlimited
                    Layout.fillWidth: true
                    height: Math.round(8 * root.metricsScale)
                    radius: height * 3 / 8
                    color: Kirigami.Theme.backgroundColor
                    border.color: Kirigami.Theme.disabledTextColor
                    border.width: 1
                    Rectangle {
                        width: parent.width * Math.min(root.extraPercent / 100, 1)
                        height: parent.height
                        radius: parent.radius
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

        Component {
            id: classicTokensComp
            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    text: i18n.tr("Token Stats (Today)")
                    font.bold: true
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }

                Repeater {
                    model: root.tokenStatsAll
                    RowLayout {
                        id: classicTokenRow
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
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                        }
                        PlasmaComponents.Label {
                            visible: modelData.isOpenCode && modelData.provider !== ""
                                && classicTokenRow.width >= Kirigami.Units.gridUnit * 15
                            text: modelData.provider
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.disabledTextColor
                            elide: Text.ElideRight
                            Layout.maximumWidth: Kirigami.Units.gridUnit * 6
                        }
                        PlasmaComponents.Label {
                            text: "↓" + root.formatTokens(modelData.input) + " ↑" + root.formatTokens(modelData.output)
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.disabledTextColor
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }
        }

        Component {
            id: classicOpencodeComp
            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                // Account and plan, from what the OpenCode CLI reports
                PlasmaComponents.Label {
                    text: i18n.tr("Account")
                    font.bold: true
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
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

                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        RowLayout {
                            Layout.fillWidth: true
                            PlasmaComponents.Label {
                                text: modelData.label + (modelData.limited ? " ●" : "")
                                font.bold: true
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                            }
                            PlasmaComponents.Label {
                                text: Math.round(root.shown(modelData.percent)) + "%"
                                color: root.getUsageColor(modelData.percent, root.useTimeAware ? modelData.timePct : undefined)
                                font.bold: true
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: root.classicBarHeight
                            radius: root.classicBarHeight / 2
                            color: Kirigami.Theme.backgroundColor
                            border.color: Kirigami.Theme.disabledTextColor
                            border.width: 1

                            Rectangle {
                                width: parent.width * Math.min(root.shown(modelData.percent) / 100, 1)
                                height: parent.height
                                radius: root.classicBarHeight / 2
                                color: root.getUsageColor(modelData.percent, root.useTimeAware ? modelData.timePct : undefined)
                            }
                            Rectangle {
                                visible: root.useTimeAware && modelData.timePct >= 0
                                x: parent.width * Math.min(root.shownTime(modelData.timePct) / 100, 1) - width / 2
                                y: -Math.round(2 * root.metricsScale)
                                width: Math.max(2, Math.round(2 * root.metricsScale))
                                height: parent.height + Math.round(4 * root.metricsScale)
                                color: Kirigami.Theme.textColor
                                opacity: 0.6
                            }
                        }

                        PlasmaComponents.Label {
                            visible: text !== ""
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            wrapMode: Text.WordWrap
                            text: {
                                var parts = []
                                if (modelData.limited) parts.push(i18n.tr("Limited"))
                                if (modelData.resetsAt > 0) {
                                    var remaining = root.formatTimeRemaining(new Date(modelData.resetsAt))
                                    if (remaining !== "") parts.push(i18n.tr("Resets:") + " " + remaining)
                                }
                                return parts.join(" · ")
                            }
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.disabledTextColor
                        }
                    }
                }

                PlasmaComponents.Label {
                    visible: root.opencode.budgets.length > 0
                    text: i18n.tr("Budgets")
                    font.bold: true
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }

                Repeater {
                    model: root.opencode.budgets

                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        RowLayout {
                            Layout.fillWidth: true
                            PlasmaComponents.Label {
                                text: root.formatUsd(modelData.spentUsd) + " / " + root.formatUsd(modelData.limitUsd)
                                font.bold: true
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                            }
                            PlasmaComponents.Label {
                                text: Math.round(modelData.percent) + "%"
                                color: root.getUsageColor(modelData.percent)
                                font.bold: true
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: root.classicBarHeight
                            radius: root.classicBarHeight / 2
                            color: Kirigami.Theme.backgroundColor
                            border.color: Kirigami.Theme.disabledTextColor
                            border.width: 1

                            Rectangle {
                                width: parent.width * Math.min(modelData.percent / 100, 1)
                                height: parent.height
                                radius: root.classicBarHeight / 2
                                color: root.getUsageColor(modelData.percent)
                            }
                        }

                        PlasmaComponents.Label {
                            visible: text !== ""
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            wrapMode: Text.WordWrap
                            text: root.opencodeMeterNote(modelData)
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.disabledTextColor
                        }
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

        Component {
            id: classicTrendComp
            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    PlasmaComponents.Label {
                        text: i18n.tr("7-day trend")
                        font.bold: true
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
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
                }

                TrendChart {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 60
                    series: root.trendSeries
                }
            }
        }

        Component {
            id: classicInstallationsComp
            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: root.installationGroups
                    ColumnLayout {
                        id: classicGroup
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        PlasmaComponents.Label {
                            text: i18n.tr(classicGroup.modelData.title)
                            font.bold: true
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        }

                        Repeater {
                            model: classicGroup.modelData.rows
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                PlasmaComponents.Label {
                                    text: modelData.name
                                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                }
                                Item { Layout.fillWidth: true }
                                PlasmaComponents.Label {
                                    text: modelData.version
                                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                    color: Kirigami.Theme.disabledTextColor
                                }
                            }
                        }
                    }
                }
            }
        }

        Component {
            id: classicLinksComp
            RowLayout {
                Layout.topMargin: Kirigami.Units.smallSpacing

                Item { Layout.fillWidth: true }
                Repeater {
                    model: root.parsedQuickLinks
                    PlasmaComponents.Button {
                        required property var modelData
                        text: modelData.name
                        icon.name: modelData.icon || "internet-web-browser"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        onClicked: Qt.openUrlExternally(modelData.url)
                    }
                }
                Item { Layout.fillWidth: true }
            }
        }

        Item {
            anchors.fill: parent
            anchors.margins: root.useCustomBackground ? Kirigami.Units.mediumSpacing : 0
            visible: !root.useCardPopup

            ColumnLayout {
                id: classicColumn
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.mediumSpacing

                    // Header
                    RowLayout {
                        visible: root.claudeShown
                        Layout.fillWidth: true
                        PlasmaComponents.Label {
                            text: i18n.tr("AI Usage")
                            font.bold: true
                            font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.3
                        }
                        ServiceStatusDot {}
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            Layout.preferredWidth: classicPlanLabel.implicitWidth + Kirigami.Units.smallSpacing * 2
                            Layout.preferredHeight: classicPlanLabel.implicitHeight + Kirigami.Units.smallSpacing
                            radius: 3
                            color: Kirigami.Theme.highlightColor
                            PlasmaComponents.Label {
                                id: classicPlanLabel
                                anchors.centerIn: parent
                                text: root.planName
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                color: Kirigami.Theme.highlightedTextColor
                            }
                        }
                    }

                    // Scrollable middle content
                    Flickable {
                        id: classicFlickable
                        Layout.fillWidth: true
                        Layout.fillHeight: fullRepItem.scrollable
                        Layout.preferredHeight: classicScrollContent.implicitHeight
                        contentHeight: classicScrollContent.implicitHeight
                        clip: true
                        interactive: contentHeight > height
                        boundsBehavior: Flickable.StopAtBounds

                        PlasmaComponents.ScrollBar.vertical: PlasmaComponents.ScrollBar {
                            id: classicScrollBar
                            policy: classicFlickable.contentHeight > classicFlickable.height
                                ? PlasmaComponents.ScrollBar.AsNeeded
                                : PlasmaComponents.ScrollBar.AlwaysOff
                            leftInset: 0
                            rightInset: 0
                            rightPadding: 0
                        }

                        ColumnLayout {
                            id: classicScrollContent
                            // Not tied to the bar's visibility (see FullView.qml), so the
                            // strip is always kept free: the classic popup's height is
                            // capped, so its bar shows often, and its rows have no
                            // margin to the right-aligned values it would cover.
                            width: classicFlickable.width - classicScrollBar.width
                            spacing: 0

                    // Neutral message when no provider has usage.
                    Rectangle {
                        visible: root.noProviderUsage
                        Layout.fillWidth: true
                        Layout.preferredHeight: classicNoProviderLabel.implicitHeight + Kirigami.Units.mediumSpacing * 2
                        radius: 5
                        color: Kirigami.Theme.neutralBackgroundColor

                        PlasmaComponents.Label {
                            id: classicNoProviderLabel
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.mediumSpacing
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            wrapMode: Text.WordWrap
                            text: i18n.tr("No provider with usage found. Sign in to Claude Code or OpenCode.")
                        }
                    }

                    // Error message
                    Rectangle {
                        visible: root.claudeShown && root.errorMsg !== "" && !root.hasTokenError && !root.hasRateLimitError
                        Layout.fillWidth: true
                        Layout.preferredHeight: classicErrorCol.implicitHeight + Kirigami.Units.largeSpacing
                        radius: 5
                        color: Kirigami.Theme.negativeBackgroundColor

                        ColumnLayout {
                            id: classicErrorCol
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.smallSpacing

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
                        Layout.preferredHeight: classicNetErrorLabel.implicitHeight + Kirigami.Units.largeSpacing
                        radius: 5
                        color: Kirigami.Theme.neutralBackgroundColor

                        PlasmaComponents.Label {
                            id: classicNetErrorLabel
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.smallSpacing
                            text: "⚠ " + i18n.tr("Network error - showing cached data")
                            color: Kirigami.Theme.neutralTextColor
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            wrapMode: Text.WordWrap
                        }
                    }

                    // Token error
                    Rectangle {
                        visible: root.claudeShown && root.hasTokenError
                        Layout.fillWidth: true
                        Layout.preferredHeight: classicTokenErrorCol.implicitHeight + Kirigami.Units.largeSpacing
                        radius: 5
                        color: Kirigami.Theme.negativeBackgroundColor

                        ColumnLayout {
                            id: classicTokenErrorCol
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.smallSpacing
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

                    // Rate limit error
                    Rectangle {
                        visible: root.claudeShown && root.hasRateLimitError
                        Layout.fillWidth: true
                        Layout.preferredHeight: classicRateLimitCol.implicitHeight + Kirigami.Units.largeSpacing
                        radius: 5
                        color: Kirigami.Theme.negativeBackgroundColor

                        ColumnLayout {
                            id: classicRateLimitCol
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.smallSpacing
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

                    ServiceStatusCard {
                        classic: true
                    }

                    Rectangle {
                        visible: root.claudeShown
                        Layout.fillWidth: true
                        height: 1
                        color: Kirigami.Theme.disabledTextColor
                        opacity: 0.3
                    }

                    // Dynamic classic sections via cardOrder
                    Repeater {
                        model: {
                            void(root.extraVisible, root.tokenStatsAll, root.hasTrend, root.opencodeHasUsage,
                                 root.installationGroups, root.parsedQuickLinks)
                            return fullRepItem.classicCardOrder.filter(function(c) {
                                if (!c.enabled || fullRepItem.classicCardComponents[c.id] === undefined) return false
                                // These can hold OpenCode data when Claude is hidden
                                if (["tokens", "opencode", "trend", "installations"].indexOf(c.id) < 0
                                        && !root.claudeShown) return false
                                return fullRepItem.classicCardVisible(c.id)
                            })
                        }
                        delegate: ColumnLayout {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 0

                            Rectangle {
                                visible: index > 0
                                Layout.fillWidth: true
                                Layout.topMargin: 2
                                Layout.bottomMargin: 2
                                height: 1
                                color: Kirigami.Theme.disabledTextColor
                                opacity: 0.3
                            }

                            Loader {
                                Layout.fillWidth: true
                                sourceComponent: fullRepItem.classicCardComponents[modelData.id] || null
                            }
                        }
                    }

                    PlasmaComponents.Label {
                        visible: root.claudeShown && (Plasmoid.configuration.refreshInterval || 5) < 5
                        text: "⚠ " + i18n.tr("Values under 5 min may cause rate limiting")
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.neutralTextColor
                        font.italic: true
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }

                        }
                    }

                    // Footer (outside Flickable, always visible)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        height: 1
                        color: Kirigami.Theme.disabledTextColor
                        opacity: 0.3
                    }

                    Rectangle {
                        visible: root.claudeShown && root.updateAvailable
                        Layout.fillWidth: true
                        Layout.preferredHeight: classicUpdateRow.implicitHeight + Kirigami.Units.smallSpacing * 2
                        radius: Kirigami.Units.cornerRadius
                        color: Qt.alpha("#D97757", 0.12)

                        RowLayout {
                            id: classicUpdateRow
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.smallSpacing

                            PlasmaComponents.Label {
                                text: "⬆ Claude Code " + root.latestVersion + " " + i18n.tr("available")
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                font.bold: true
                                color: "#D97757"
                            }
                            Item { Layout.fillWidth: true }
                            PlasmaComponents.Button {
                                text: i18n.tr("Update")
                                icon.name: "update-none"
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                onClicked: root.launchInTerminal("claude update")
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents.Label {
                            text: {
                                if (root.noProviderUsage) return ""
                                var updated = root.claudeShown ? root.lastUpdate : ""
                                if (updated === "" && root.opencodeHasUsage) updated = root.opencode.lastUpdatedText
                                if (updated !== "") return i18n.tr("Updated:") + " " + updated
                                var known = root.claudeShown ? root.hasKnownError : false
                                return known && !root.isLoading ? "" : i18n.tr("Loading...")
                            }
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                            color: Kirigami.Theme.disabledTextColor
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                        }
                        // Widget update: green pill, opens the fork's GitHub page
                        Rectangle {
                            visible: root.widgetUpdateAvailable
                            Layout.preferredWidth: classicWidgetUpdateLabel.implicitWidth + Kirigami.Units.largeSpacing
                            Layout.preferredHeight: classicWidgetUpdateLabel.implicitHeight + Kirigami.Units.smallSpacing
                            radius: height / 2
                            color: Qt.alpha(Kirigami.Theme.positiveTextColor, classicWidgetUpdateMouse.containsMouse ? 0.3 : 0.18)

                            PlasmaComponents.Label {
                                id: classicWidgetUpdateLabel
                                anchors.centerIn: parent
                                text: "⬆ " + i18n.tr("Widget update") + " " + root.widgetLatestVersion
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                font.bold: true
                                color: Kirigami.Theme.positiveTextColor
                            }

                            MouseArea {
                                id: classicWidgetUpdateMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openWidgetUpdates()
                            }
                        }
                        PlasmaComponents.ToolButton {
                            visible: root.canReloadSession
                            enabled: !root.reloadSessionDisabled
                            icon.name: "user-identity"
                            text: i18n.tr("Reload session")
                            display: QQC2.AbstractButton.IconOnly
                            onClicked: root.reloadSession()
                            QQC2.ToolTip.visible: hovered
                            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            QQC2.ToolTip.text: i18n.tr("Reload session") + ": "
                                + i18n.tr("Signs in to Claude Code again to refresh the plan and session.")
                        }
                        PlasmaComponents.Button {
                            icon.name: "view-refresh"
                            text: i18n.tr("Refresh")
                            onClicked: root.refresh()
                        }
                    }

                }
            }
        }

    Timer {
        id: rateLimitRetryTimer
        interval: root.rateLimitBackoffMs
        running: root.hasRateLimitError && !root.usageUnsafe
        repeat: true
        onTriggered: {
            console.log("Claude Usage: Backoff retry, interval:", interval/1000, "s")
            loadUsage(false)
        }
    }

    // Custom endpoint: Retry-After, else 5, 10, 15 min. Claude Code's
    // /usage: 15, 30, 60 min.
    readonly property int rateLimitBackoffMs: root.rateLimitRetryMs > 0
        ? root.rateLimitRetryMs + 10000
        : (Plasmoid.configuration.baseUrl || "").trim() !== ""
            ? Math.min((root.rateLimitRetryCount + 1) * 300000, 900000)
            : [900000, 1800000, 3600000][Math.min(Math.max(root.rateLimitRetryCount - 1, 0), 2)]

    // A /usage run starts Claude Code (several seconds of CPU), so it polls
    // every 3 minutes at most; the custom endpoint keeps the 1 minute floor.
    readonly property int refreshIntervalMinutes: Math.max(Plasmoid.configuration.refreshInterval || 5,
        (Plasmoid.configuration.baseUrl || "").trim() !== "" ? 1 : 3)
    // Idle rate: with no Claude Code process running (in any visibility
    // mode) only other devices can change the usage, so Claude Code is run
    // every 30 minutes at most. A process starting fetches at once, and
    // Refresh always runs.
    readonly property int idleIntervalMinutes: 30
    readonly property int usageIntervalMs: ((Plasmoid.configuration.baseUrl || "").trim() !== "" || root.claudeProcessRunning
        ? root.refreshIntervalMinutes : Math.max(root.refreshIntervalMinutes, root.idleIntervalMinutes)) * 60000

    Timer {
        id: refreshTimer
        interval: root.usageIntervalMs
        running: !root.hasRateLimitError && !root.usageUnsafe
        repeat: true
        onTriggered: loadUsage(false)
    }

    // Today's target: the weekly limit shared evenly over the workdays of the
    // weekly window (Mon-Fri, Sun-Thu or every day), summed up to the end of
    // today. A date belongs to the window that contains its noon, so a window
    // that resets at 02:00 on a Tuesday counts that Tuesday in the next window.
    // Before the window's first workday, the target is that first workday's
    // share.
    //
    // Today's allowance is the target minus the weekly usage at the start of
    // the day, so the meter starts at 0% every morning and reaches 100% when
    // the weekly usage reaches the target. On the last workday of 66% used at
    // midnight and 70% now, that is 4 of 34: 12%, not 70%. Past the target,
    // the overshoot counts in workday shares: 150% = half a share over.
    //
    // The usage at the start of the day is the last trend sample before
    // midnight if it is less than an hour old, or if the usage has not grown
    // since it (weekly usage only grows, so it was the same at midnight).
    // Otherwise usage between that sample and the first one of today (the PC
    // was off, maybe with work done elsewhere) may belong to either day, so
    // the day counts from the first sample of today and `since` says from
    // when. Before the first sample of today it counts from the latest usage.
    //
    // On a day off with today's target already reached and nothing used today
    // there is nothing to show, so `idle` is set and the meters show a dash.
    //
    // Once the reset time has passed and no fetch has brought the new one in
    // yet, the next window has started with nothing used in it.
    function computeDailyTarget(resetTime, weeklyUsed, samples, days, now) {
        if (!resetTime) return null
        var week = 604800000
        var end = resetTime.getTime()
        if (now >= end) {
            end += Math.floor((now - end) / week + 1) * week
            weeklyUsed = 0
        }
        var start = end - week
        if (now < start) return null

        function counts(d) {
            var noon = new Date(d.getFullYear(), d.getMonth(), d.getDate(), 12).getTime()
            var day = d.getDay()
            var workday = days === "all" ? true
                : days === "sun-thu" ? day <= 4
                : day >= 1 && day <= 5
            return workday && noon >= start && noon < end
        }
        var first = new Date(start)
        var today = new Date(now)
        var todayMidnight = new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime()
        var total = 0
        var done = 0
        for (var i = -1; i < 9; i++) {
            var d = new Date(first.getFullYear(), first.getMonth(), first.getDate() + i)
            if (!counts(d)) continue
            total++
            if (d.getTime() <= todayMidnight) done++
        }
        if (total === 0) return null
        var share = 100 / total
        var target = Math.max(done, 1) * share

        var dayStart = Math.max(todayMidnight, start)
        var startUsed = 0
        var since = null
        if (dayStart > start) {
            var beforeMidnight = null
            var firstToday = null
            var list = samples || []
            for (var j = list.length - 1; j >= 0; j--) {
                var sample = list[j]
                if (sample.t < start || sample.t > now) continue
                if (sample.t <= dayStart) {
                    beforeMidnight = sample
                    break
                }
                firstToday = sample
            }
            var firstUsed = firstToday ? firstToday.weekly : weeklyUsed
            if (beforeMidnight && (dayStart - beforeMidnight.t <= 3600000 || beforeMidnight.weekly >= firstUsed)) {
                startUsed = beforeMidnight.weekly
            } else {
                startUsed = firstUsed
                if (firstToday) since = firstToday.t
            }
        }
        startUsed = Math.min(startUsed, weeklyUsed)

        var idle = !counts(today) && startUsed >= target && weeklyUsed <= startUsed
        var pct = idle ? 0
            : weeklyUsed >= target ? 100 + (weeklyUsed - target) / share * 100
            : (weeklyUsed - startUsed) / (target - startUsed) * 100
        return {
            target: target,
            pct: pct,
            idle: idle,
            weeklyUsed: weeklyUsed,
            leftToday: Math.max(0, target - weeklyUsed),
            since: since,
            workdaysLeft: total - done + (counts(today) ? 1 : 0)
        }
    }

    function elapsedPct(resetTime, periodMs) {
        if (!resetTime) return -1
        var remaining = resetTime.getTime() - root.nowTick
        if (remaining <= 0 || remaining > periodMs) return -1
        return Math.max(0, Math.min(100, (periodMs - remaining) / periodMs * 100))
    }

    // Level 0 = ok, 1 = warn, 2 = bad. The server severity can only raise it.
    function getUsageColor(percent, timePct, severity) {
        var level
        if (timePct === undefined || timePct === null || timePct < 0) {
            level = percent < 50 ? 0 : (percent < 80 ? 1 : 2)
        } else {
            level = (percent >= 100 || percent > timePct) ? 2 : (percent > timePct * 0.75 ? 1 : 0)
        }
        level = Math.max(level, severityLevel(severity))
        return [Kirigami.Theme.positiveTextColor, Kirigami.Theme.neutralTextColor, Kirigami.Theme.negativeTextColor][level]
    }

    // Only "normal" has been observed so far; "warning" maps to warn, and any
    // other non-normal value is treated as critical.
    function severityLevel(severity) {
        if (!severity || severity === "normal") return 0
        return severity === "warning" ? 1 : 2
    }

    // Amounts come in minor units (cents) of the account's own currency
    function formatMoney(minor) {
        var value = (minor / Math.pow(10, root.extraDecimals)).toFixed(root.extraDecimals)
        return root.extraCurrency === "USD" ? "$" + value : value + " " + root.extraCurrency
    }

    function checkFieldAlert(field, label, percent, timePct, thresholds) {
        var last = root.alertedThresholds[field] || 0

        if (percent < thresholds[0]) {
            if (last !== 0) {
                var updated = root.alertedThresholds
                updated[field] = 0
                root.alertedThresholds = updated
                if (last >= 95 && percent < 20) {
                    sendNotification(i18n.tr("Quota Reset"), label + ": " + i18n.tr("quota has been reset. Claude is ready to use again."))
                }
            }
            return
        }

        var crossed = 0
        for (var i = 0; i < thresholds.length; i++) {
            if (percent >= thresholds[i]) crossed = thresholds[i]
        }
        if (crossed <= last) return

        var updatedUp = root.alertedThresholds
        updatedUp[field] = crossed
        root.alertedThresholds = updatedUp

        if (root.useTimeAware && crossed < 90 && timePct >= 0 && percent <= timePct) return

        sendNotification(i18n.tr("Usage Notice"), label + " " + i18n.tr("usage has reached") + " " + Math.round(percent) + "%")
    }

    function checkAlerts() {
        if (!root.sessionIdle)
            checkFieldAlert("session", i18n.tr("Session (5hr)"), root.sessionUsagePercent, root.sessionTimePct, [50, 80, 95])
        checkFieldAlert("weekly", i18n.tr("Weekly (7day)"), root.weeklyUsagePercent, root.weeklyTimePct, [95])
        if (root.extraEnabled && root.extraLimitCents > 0) {
            checkFieldAlert("extra", i18n.tr("Extra Usage"), root.extraPercent, -1, [50, 80, 95])
        }
    }

    function modelRank(id) {
        var families = ["fable", "opus", "sonnet", "haiku"]
        var lower = id.toLowerCase()
        for (var i = 0; i < families.length; i++) {
            if (lower.indexOf(families[i]) !== -1) return i
        }
        return families.length
    }

    function modelVersion(id) {
        var m = id.toLowerCase().match(/(?:fable|opus|sonnet|haiku)[-_ ]?(\d+(?:[.-]\d+)?)/)
        return m ? parseFloat(m[1].replace("-", ".")) : 0
    }

    function sortModels(list, idField) {
        list.sort(function(a, b) {
            var ra = modelRank(a[idField]), rb = modelRank(b[idField])
            if (ra !== rb) return ra - rb
            return modelVersion(b[idField]) - modelVersion(a[idField])
        })
        return list
    }

    function prettyModelName(id) {
        var m = id.match(/(fable|opus|sonnet|haiku)[-_ ]?(\d+(?:[.-]\d+)?)?/i)
        if (!m) return id
        var family = m[1].charAt(0).toUpperCase() + m[1].slice(1).toLowerCase()
        var version = (m[2] || "").replace("-", ".")
        return version ? family + " " + version : family
    }

    function formatTokens(n) {
        if (n >= 1e9) return (n / 1e9).toFixed(1) + "B"
        if (n >= 1e6) return (n / 1e6).toFixed(1) + "M"
        if (n >= 1e3) return (n / 1e3).toFixed(1) + "k"
        return "" + n
    }

    function modelDisplayName(key) {
        if (key === "fable") return "Fable 5"
        if (key === "sonnet") return i18n.tr("Sonnet")
        if (key === "opus") return i18n.tr("Opus")
        return key.charAt(0).toUpperCase() + key.slice(1)
    }

    function modelBarColor(key, percent) {
        return key === "fable" ? "#D97757" : getUsageColor(percent)
    }

    // ===== Service status =====
    // status.claude.com, read for the two components this widget's users
    // depend on. The page headline covers every component, so a Cowork
    // incident would show as a warning here while Claude Code and the API work.
    readonly property var watchedComponents: ["Claude Code", "Claude API (api.anthropic.com)"]
    property var serviceIssues: []
    property string serviceIncident: ""
    property double serviceCheckedAt: 0
    // A state nobody has confirmed for a while is dropped instead of shown.
    readonly property int serviceMaxAgeMs: Math.max(1800000, Math.max(Plasmoid.configuration.refreshInterval || 5, 1) * 180000)
    readonly property bool serviceProblem: Plasmoid.configuration.enableStatusCheck !== false
        && root.serviceIssues.length > 0
        && root.nowTick - root.serviceCheckedAt <= root.serviceMaxAgeMs
    readonly property bool serviceStatusKnown: Plasmoid.configuration.enableStatusCheck !== false
        && root.serviceCheckedAt > 0
        && root.nowTick - root.serviceCheckedAt <= root.serviceMaxAgeMs
    readonly property bool serviceOutage: root.serviceProblem && root.serviceIssues.some(function(c) {
        return c.status === "partial_outage" || c.status === "major_outage"
    })

    Plasma5Support.DataSource {
        id: serviceStatusChecker
        engine: "executable"
        interval: Math.max(Plasmoid.configuration.refreshInterval || 5, 1) * 60000
        connectedSources: Plasmoid.configuration.enableStatusCheck !== false
            ? ["curl -sS" + curlProxyArg() + " --max-time 10 https://status.claude.com/api/v2/summary.json 2>/dev/null"] : []

        // Only the service* properties change here. Nothing connectedSources
        // depends on may change inside the handler (see authWatcher).
        onNewData: function(sourceName, data) {
            var stdout = (data["stdout"] || "").trim()
            if (stdout === "") return
            try {
                root.applyServiceStatus(JSON.parse(stdout))
            } catch (e) {
                console.log("Claude Usage: service status parse error:", e)
            }
        }
    }

    // Maintenance is planned and announced in advance, so it is not shown.
    // Every other status except "operational" is a problem, including values
    // Statuspage adds later.
    function applyServiceStatus(summary) {
        var components = summary && Array.isArray(summary.components) ? summary.components : null
        if (!components) return
        // Components with the same status share one entry, so an outage of
        // both reads "Claude API, Claude Code: Major outage" once.
        var issues = []
        var affected = []
        for (var i = 0; i < components.length; i++) {
            var c = components[i] || {}
            if (root.watchedComponents.indexOf(c.name) >= 0
                    && c.status !== "operational" && c.status !== "under_maintenance") {
                affected.push(c.name)
                // "Claude API (api.anthropic.com)" is shown as "Claude API".
                var name = String(c.name).replace(/\s*\(.*\)$/, "")
                var same = issues.filter(function(issue) { return issue.status === String(c.status) })
                if (same.length > 0)
                    same[0].name += ", " + name
                else
                    issues.push({ name: name, status: String(c.status) })
            }
        }
        // The title of the first incident that names an affected component.
        var incidents = Array.isArray(summary.incidents) ? summary.incidents : []
        var incident = ""
        for (var j = 0; j < incidents.length && affected.length > 0 && incident === ""; j++) {
            var parts = (incidents[j] || {}).components
            if (!Array.isArray(parts)) continue
            for (var k = 0; k < parts.length; k++) {
                if (affected.indexOf((parts[k] || {}).name) >= 0) {
                    incident = String(incidents[j].name || "")
                    break
                }
            }
        }
        root.serviceIssues = issues
        root.serviceIncident = incident
        root.serviceCheckedAt = Date.now()
    }

    function serviceStatusText(status) {
        if (status === "degraded_performance") return i18n.tr("Degraded performance")
        if (status === "partial_outage") return i18n.tr("Partial outage")
        if (status === "major_outage") return i18n.tr("Major outage")
        return i18n.tr("Service disruption")
    }

    // ===== Widget update check =====
    // Asks this fork's GitHub repository (raw metadata.json) for its latest
    // version once a day. Only a low-key label in the popup footer shows it.
    readonly property string widgetMetadataUrl: "https://raw.githubusercontent.com/hosua/plasma-ai-provider-usage/main/metadata.json"
    readonly property string widgetUpdatesUrl: "https://github.com/hosua/plasma-ai-provider-usage"
    readonly property string widgetVersion: Plasmoid.metaData.version || ""
    property string widgetLatestVersion: ""
    readonly property bool widgetUpdateAvailable: Plasmoid.configuration.checkWidgetUpdates !== false
        && root.widgetVersion !== "" && root.widgetLatestVersion !== ""
        && isNewerVersion(root.widgetLatestVersion, root.widgetVersion)

    Plasma5Support.DataSource {
        id: widgetUpdateChecker
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            var stdout = data["stdout"] || ""
            disconnectSource(sourceName)
            var version = UsageParse.parseWidgetMetadataVersion(stdout)
            if (version !== "") {
                root.widgetLatestVersion = version
                widgetUpdateTimer.interval = 86400000
                console.log("Claude Usage: widget latest version:", root.widgetLatestVersion, "installed:", root.widgetVersion)
            } else {
                // offline at login, a 404 or invalid metadata.json: retry in an hour
                widgetUpdateTimer.interval = 3600000
            }
        }
    }

    Timer {
        id: widgetUpdateTimer
        interval: 120000   // first check shortly after login, then daily
        running: Plasmoid.configuration.checkWidgetUpdates !== false
        repeat: true
        onTriggered: widgetUpdateChecker.connectSource("curl -sS" + curlProxyArg() + " --max-time 10 " + root.widgetMetadataUrl + " 2>/dev/null")
    }

    Plasma5Support.DataSource {
        id: widgetUpdateLauncher
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) { disconnectSource(sourceName) }
    }

    // Opens the fork's GitHub page (not the original KDE Store entry, which
    // would install the original author's widget instead of this fork).
    function openWidgetUpdates() {
        widgetUpdateLauncher.connectSource("sh -c 'xdg-open " + root.widgetUpdatesUrl + " >/dev/null 2>&1 &'")
    }

    // "Show remaining instead of used" (General tab). Only what is drawn flips;
    // colours, alerts and the trend keep working on the usage itself.
    readonly property bool showRemaining: Plasmoid.configuration.showRemaining === true
    function shown(percent) {
        return root.showRemaining ? Math.max(0, 100 - percent) : percent
    }
    // The elapsed-time marker flips with the bar, so the two still compare
    function shownTime(timePct) {
        return root.showRemaining && timePct >= 0 ? 100 - Math.min(timePct, 100) : timePct
    }
    readonly property string percentSuffix: root.showRemaining ? " " + i18n.tr("left") : ""

    // OpenCode meters for the popup/tooltip: only the enabled ones with data.
    readonly property var opencodeMeters: {
        var list = []
        if (!root.opencodeHasUsage) return list
        var p = root.opencode
        if (Plasmoid.configuration.opencodeShowRolling !== false && p.hasRolling)
            list.push({ id: "rolling", label: i18n.tr("Rolling (5h)"), percent: p.rollingPercent,
                        timePct: p.rollingTimePct, resetsAt: p.rollingResetsAt, limited: p.rollingLimited })
        if (Plasmoid.configuration.opencodeShowWeekly !== false && p.hasWeekly)
            list.push({ id: "weekly", label: i18n.tr("Weekly"), percent: p.weeklyPercent,
                        timePct: p.weeklyTimePct, resetsAt: p.weeklyResetsAt, limited: p.weeklyLimited })
        if (Plasmoid.configuration.opencodeShowMonthly !== false && p.hasMonthly)
            list.push({ id: "monthly", label: i18n.tr("Monthly"), percent: p.monthlyPercent,
                        timePct: p.monthlyTimePct, resetsAt: p.monthlyResetsAt, limited: p.monthlyLimited })
        return list
    }

    // Optional small note after an OpenCode row: "Limited · 3h 12m"
    function opencodeMeterNote(meter) {
        if (!meter) return ""
        var parts = []
        if (meter.limited) parts.push(i18n.tr("Limited"))
        if (meter.resetsAt > 0) {
            var remaining = root.formatTimeRemaining(new Date(meter.resetsAt))
            if (remaining !== "") parts.push(remaining)
        }
        return parts.join(" · ")
    }

    function formatUsd(amount) {
        var n = Number(amount)
        if (isNaN(n)) n = 0
        return "$" + n.toFixed(2)
    }

    function isNewerVersion(a, b) {
        var pa = a.split(".").map(Number)
        var pb = b.split(".").map(Number)
        for (var i = 0; i < 3; i++) {
            if ((pa[i] || 0) > (pb[i] || 0)) return true
            if ((pa[i] || 0) < (pb[i] || 0)) return false
        }
        return false
    }

    // While an update is shown, notice `claude update`: every 30 minutes and
    // whenever the popup opens (it used to run every minute).
    onExpandedChanged: if (root.expanded && root.updateAvailable) versionReader.connectSource("claude --version 2>/dev/null")

    Timer {
        id: versionRecheckTimer
        interval: 1800000
        running: root.updateAvailable && Plasmoid.configuration.enableUpdateCheck !== false
        repeat: true
        onTriggered: versionReader.connectSource("claude --version 2>/dev/null")
    }

    Plasma5Support.DataSource {
        id: updateChecker
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            var stdout = (data["stdout"] || "").trim()
            disconnectSource(sourceName)
            if (stdout.length > 2) {
                try {
                    root.latestVersion = JSON.parse(stdout).version || ""
                    console.log("Claude Usage: latest version:", root.latestVersion, "installed:", root.claudeVersion)
                } catch (e) { console.log("Claude Usage: update check parse error:", e) }
            } else {
                console.log("Claude Usage: update check failed, no response")
            }
        }
    }

    function checkForUpdate() {
        if (Plasmoid.configuration.enableUpdateCheck === false) return
        updateChecker.connectSource("curl -sS" + curlProxyArg() + " --max-time 10 https://registry.npmjs.org/@anthropic-ai/claude-code/latest 2>/dev/null")
    }

    // Reset countdown for a model limit
    function limitResetNote(entry) {
        if (!entry || !entry.resetsAt) return ""
        void(root.nowTick)
        return formatTimeRemaining(new Date(entry.resetsAt))
    }

    function formatTimeRemaining(resetTime) {
        if (!resetTime) return ""
        var now = new Date()
        var diff = resetTime.getTime() - now.getTime()
        if (diff <= 0) return ""

        var hours = Math.floor(diff / (1000 * 60 * 60))
        var minutes = Math.floor((diff % (1000 * 60 * 60)) / (1000 * 60))

        if (hours > 24) {
            var days = Math.floor(hours / 24)
            hours = hours % 24
            return days + i18n.tr("d") + " " + hours + i18n.tr("h")
        } else if (hours > 0) {
            return hours + i18n.tr("h") + " " + minutes + i18n.tr("m")
        } else {
            return minutes + i18n.tr("m")
        }
    }

    // Install icon to system theme for about page
    Plasma5Support.DataSource {
        id: iconInstaller
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) { disconnectSource(sourceName) }
    }

    Component.onCompleted: {
        console.log("Claude Usage: Widget loaded")
        reloadQuickLinks()
        var iconSource = Qt.resolvedUrl("../icons/claude-usage-widget.svg").toString().replace("file://", "")
        iconInstaller.connectSource("bash -c 'ICON_DIR=${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps && mkdir -p $ICON_DIR && cp \"" + iconSource + "\" $ICON_DIR/claude-usage-widget.svg && chmod 644 $ICON_DIR/claude-usage-widget.svg 2>/dev/null'")
        loadCache()
        versionReader.connectSource("claude --version 2>/dev/null")
        if (Plasmoid.configuration.enableUpdateCheck !== false) checkForUpdate()
        refreshTokenStats()
        loadUsage(false)
        updateProcessVisibility()
    }

    // Only use custom background on desktop, panel keeps default Plasma background
    readonly property bool isOnPanel: Plasmoid.location === PlasmaCore.Types.TopEdge
        || Plasmoid.location === PlasmaCore.Types.BottomEdge
        || Plasmoid.location === PlasmaCore.Types.LeftEdge
        || Plasmoid.location === PlasmaCore.Types.RightEdge

    readonly property bool useCustomBackground: !isOnPanel && Plasmoid.configuration.backgroundOpacity < 1.0

    // "Fully hide widget" sets HiddenStatus, which panels and the system tray honour but
    // the desktop containment does not. On the desktop, hide content and background instead.
    readonly property bool desktopHidden: !isOnPanel && root.processHidden

    Plasmoid.backgroundHints: (root.useCustomBackground || root.desktopHidden) ? PlasmaCore.Types.NoBackground : PlasmaCore.Types.DefaultBackground

    Rectangle {
        visible: root.useCustomBackground && !root.desktopHidden
        anchors.fill: parent
        color: "transparent"
        radius: Kirigami.Units.cornerRadius
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
        border.width: 1

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Kirigami.Theme.backgroundColor
            opacity: Plasmoid.configuration.backgroundOpacity
        }
    }

    Plasmoid.icon: "claude-usage-widget"
    toolTipMainText: i18n.tr("AI Usage")
    toolTipItem: Loader {
        id: tooltipLoader

        Layout.minimumWidth: item ? item.implicitWidth : 0
        Layout.maximumWidth: item ? item.implicitWidth : 0
        Layout.minimumHeight: item ? item.implicitHeight : 0
        Layout.maximumHeight: item ? item.implicitHeight : 0

        source: Qt.resolvedUrl("Tooltip.qml")
    }
    // Plain-text fallback; Plasma also uses it for Accessible.description.
    // The visual tooltip is Tooltip.qml (toolTipItem above).
    toolTipSubText: {
        if (root.noProviderUsage)
            return i18n.tr("No provider with usage found. Sign in to Claude Code or OpenCode.")
        var parts = []
        if (root.claudeShown) {
            var claudeStart = parts.length
            if (root.claudeReLoginOnly) {
                parts.push(i18n.tr("Re-login required"))
            } else if (!root.metricsVisible) {
                var claudeError = root.signedOut && !root.baseUrl ? root.errorTitle + " - " + root.signInHint : root.errorMsg
                if (claudeError !== "") parts.push(claudeError)
            } else {
                if (Plasmoid.configuration.showSession !== false) {
                    var sessionStr = i18n.tr("Session (5hr)") + ": " + Math.round(root.shown(root.sessionUsagePercent)) + "%" + root.percentSuffix
                    var sessionRemaining = formatTimeRemaining(root.sessionResetTime)
                    if (sessionRemaining) sessionStr += " (" + sessionRemaining + ")"
                    parts.push(sessionStr)
                }
                if (Plasmoid.configuration.showWeekly !== false) {
                    var weeklyStr = i18n.tr("Weekly (7day)") + ": " + Math.round(root.shown(root.weeklyUsagePercent)) + "%" + root.percentSuffix
                    var weeklyRemaining = formatTimeRemaining(root.weeklyResetTime)
                    if (weeklyRemaining) weeklyStr += " (" + weeklyRemaining + ")"
                    parts.push(weeklyStr)
                }
                for (var i = 0; i < root.modelLimits.length; i++) {
                    if (root.isModelShownInPanel(root.modelLimits[i].label))
                        parts.push(root.modelLimits[i].label + ": " + Math.round(root.shown(root.modelLimits[i].percent)) + "%" + root.percentSuffix)
                }
                if (root.dailyTarget)
                    parts.push(i18n.tr("Today") + ": " + root.dailyTargetText + (root.dailyTargetIdle ? "" : root.percentSuffix)
                        + (root.dailyTarget.since !== null
                            ? " (" + i18n.tr("Counted from:") + " " + Qt.formatTime(new Date(root.dailyTarget.since), "hh:mm") + ")"
                            : ""))
                if (root.serviceProblem) {
                    for (var j = 0; j < root.serviceIssues.length; j++)
                        parts.push("⚠ " + root.serviceIssues[j].name + ": " + root.serviceStatusText(root.serviceIssues[j].status))
                }
            }
            if (parts.length === claudeStart)
                parts.push(i18n.tr("Claude Code"))
        }
        if (root.opencodeHasUsage) {
            var opencodeStart = parts.length
            var opencodeParts = []
            var meters = root.opencodeMeters
            for (var k = 0; k < meters.length; k++) {
                var meter = meters[k]
                var label = meter.id === "rolling" ? i18n.tr("5h")
                    : (meter.id === "weekly" ? i18n.tr("Weekly") : i18n.tr("Monthly"))
                var meterStr = label + " " + Math.round(root.shown(meter.percent)) + "%" + root.percentSuffix
                var meterRemaining = meter.resetsAt > 0 ? root.formatTimeRemaining(new Date(meter.resetsAt)) : ""
                if (meterRemaining) meterStr += " (" + meterRemaining + ")"
                opencodeParts.push(meterStr)
            }
            if (opencodeParts.length > 0)
                parts.push(i18n.tr("OpenCode") + ": " + opencodeParts.join(" · "))
            if (parts.length === opencodeStart) {
                if (root.opencode.budgets.length > 0)
                    parts.push(i18n.tr("OpenCode Go") + ": " + root.formatUsd(root.opencode.budgets[0].spentUsd)
                        + " / " + root.formatUsd(root.opencode.budgets[0].limitUsd))
                else
                    parts.push(i18n.tr("OpenCode Go"))
            }
        }
        if (parts.length === 0 && (root.claudePending || root.opencodePending))
            return i18n.tr("Loading...")
        return parts.join(" | ")
    }
}
