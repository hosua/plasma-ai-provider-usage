.pragma library

/*
    SPDX-FileCopyrightText: 2026 izll
    SPDX-License-Identifier: GPL-3.0-or-later

    Pure parsing helpers for the usage data, kept out of main.qml so they can
    be tested offscreen (tests/parse_test.qml). No QML types, no i18n here.

    Two sources produce the same normalised object (see emptyUsage()):
      - parseUsageReport(): the `usage_report` Claude Code prints for
        `claude -p "/usage" --output-format stream-json` (the default path)
      - parseOauthUsage(): the old usage API shape, still returned by a
        custom base URL (the "Custom usage endpoint (API key)" setting)

    parseRunnerOutput() reads the line protocol of
    contents/scripts/usage_report.sh, and interpretRun() turns it into one
    state the widget acts on.
*/

// ISO 4217 currencies without a minor unit
var ZERO_DECIMAL_CURRENCIES = ["BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW",
                               "PYG", "RWF", "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF"]

function currencyDecimals(code) {
    return ZERO_DECIMAL_CURRENCIES.indexOf(String(code || "").toUpperCase()) >= 0 ? 0 : 2
}

function num(v) {
    var n = Number(v)
    return (v === null || v === undefined || v === "" || isNaN(n)) ? 0 : n
}

// Milliseconds since the epoch, 0 when missing or unreadable. The report
// carries microseconds ("...:00.011529+00:00"); only three digits are kept so
// every JS engine reads it.
function parseIsoMs(s) {
    if (s === null || s === undefined || s === "") return 0
    if (typeof s === "number") return s < 1e12 ? s * 1000 : s
    var t = Date.parse(String(s).replace(/(\.\d{3})\d+/, "$1"))
    return isNaN(t) ? 0 : t
}

function emptyUsage() {
    return {
        session: 0, sessionKnown: false, sessionResetsAt: 0, sessionActive: false, sessionSeverity: "",
        weekly: 0, weeklyKnown: false, weeklyResetsAt: 0, weeklyActive: false, weeklySeverity: "",
        modelLimits: [],
        modelUsage: [],          // [{key, percent}] from seven_day_<model> keys (old shape only)
        hasSonnet: false, sonnet: 0,
        hasOpus: false, opus: 0,
        extra: {
            enabled: false, unlimited: false,
            usedCents: 0, limitCents: 0,
            currency: "USD", decimals: 2,
            disabledReason: ""   // #58; the usage report does not carry it
        }
    }
}

function scopeName(v) {
    if (!v) return ""
    if (typeof v === "string") return v
    return v.display_name ? String(v.display_name) : ""
}

// What a row is scoped to: "model", "surface", or "" (only a kind)
function limitScope(entry) {
    var scope = (entry && entry.scope) || {}
    if (scopeName(scope.model)) return "model"
    if (scopeName(scope.surface)) return "surface"
    return ""
}

// "team_weekly" -> "Team weekly"
function kindLabel(kind) {
    var s = String(kind || "").replace(/_/g, " ").trim()
    return s ? s.charAt(0).toUpperCase() + s.slice(1) : ""
}

// The name of a scoped limit: model, then surface (an object with
// display_name; a plain string is accepted too), then the readable kind.
function limitLabel(entry) {
    var scope = (entry && entry.scope) || {}
    return scopeName(scope.model) || scopeName(scope.surface) || kindLabel(entry && entry.kind)
}

function deriveFamilies(u) {
    for (var i = 0; i < u.modelLimits.length; i++) {
        var l = u.modelLimits[i]
        var lower = String(l.label).toLowerCase()
        if (!u.hasSonnet && lower.indexOf("sonnet") >= 0) { u.hasSonnet = true; u.sonnet = l.percent }
        if (!u.hasOpus && lower.indexOf("opus") >= 0) { u.hasOpus = true; u.opus = l.percent }
    }
}

// Shared by both shapes: rows classified on `kind`, never on the label.
function applyLimits(u, limits) {
    for (var i = 0; i < limits.length; i++) {
        var entry = limits[i] || {}
        if (entry.kind === "session") {
            u.sessionKnown = true
            u.session = num(entry.percent)
            u.sessionActive = !!entry.is_active
            u.sessionSeverity = entry.severity ? String(entry.severity) : ""
            u.sessionResetsAt = parseIsoMs(entry.resets_at)
            continue
        }
        if (entry.kind === "weekly_all") {
            u.weeklyKnown = true
            u.weekly = num(entry.percent)
            u.weeklyActive = !!entry.is_active
            u.weeklySeverity = entry.severity ? String(entry.severity) : ""
            u.weeklyResetsAt = parseIsoMs(entry.resets_at)
            continue
        }
        u.modelLimits.push({
            label: limitLabel(entry),
            percent: num(entry.percent),
            isActive: !!entry.is_active,
            resetsAt: parseIsoMs(entry.resets_at),
            severity: entry.severity ? String(entry.severity) : "",
            scope: limitScope(entry)
        })
    }
}

// extra_usage of either shape. monthly_limit null with extra usage on means
// no cap. decimal_places only exists in the old shape.
function parseExtra(extra) {
    var e = emptyUsage().extra
    extra = extra || {}
    var limit = extra.monthly_limit
    var hasLimit = typeof limit === "number" && limit > 0
    e.unlimited = !!extra.is_enabled && (limit === null || limit === undefined)
    e.enabled = !!extra.is_enabled && (hasLimit || e.unlimited)
    e.usedCents = num(extra.used_credits)
    e.limitCents = hasLimit ? limit : 0
    e.currency = extra.currency ? String(extra.currency) : "USD"
    e.decimals = typeof extra.decimal_places === "number" ? extra.decimal_places : currencyDecimals(e.currency)
    e.disabledReason = (!extra.is_enabled && !extra.user_disabled && extra.disabled_reason)
        ? String(extra.disabled_reason) : ""
    return e
}

// usage_report from Claude Code. Returns null when it holds no limits
// (rate_limits or limits null): the caller decides what that means.
function parseUsageReport(report) {
    if (!report || !report.rate_limits) return null
    var rl = report.rate_limits
    if (!Array.isArray(rl.limits)) return null
    var u = emptyUsage()
    applyLimits(u, rl.limits)
    deriveFamilies(u)
    u.extra = parseExtra(rl.extra_usage)
    return u
}

// The old usage API shape (custom base URL)
function parseOauthUsage(data) {
    var u = emptyUsage()
    data = data || {}
    var fiveHour = data.five_hour || null
    var sevenDay = data.seven_day || null
    if (fiveHour) {
        u.sessionKnown = true
        u.session = num(fiveHour.utilization)
        u.sessionResetsAt = parseIsoMs(fiveHour.resets_at)
    }
    if (sevenDay) {
        u.weeklyKnown = true
        u.weekly = num(sevenDay.utilization)
        u.weeklyResetsAt = parseIsoMs(sevenDay.resets_at)
    }
    if (Array.isArray(data.limits) && data.limits.length > 0) {
        // The limits array also has session/weekly rows; the utilization
        // fields above stay the source of the percentages and resets there.
        var keep = { session: u.session, sessionResetsAt: u.sessionResetsAt, sessionKnown: u.sessionKnown,
                     weekly: u.weekly, weeklyResetsAt: u.weeklyResetsAt, weeklyKnown: u.weeklyKnown }
        applyLimits(u, data.limits)
        for (var k in keep) u[k] = keep[k]
    } else {
        if (data.seven_day_sonnet) u.modelLimits.push({ label: "Sonnet", percent: num(data.seven_day_sonnet.utilization),
                                                        isActive: false, resetsAt: 0, severity: "", scope: "model" })
        if (data.seven_day_opus) u.modelLimits.push({ label: "Opus", percent: num(data.seven_day_opus.utilization),
                                                      isActive: false, resetsAt: 0, severity: "", scope: "model" })
    }
    var nonModelKeys = ["oauth_apps", "cowork", "omelette"]
    for (var key in data) {
        var m = key.match(/^seven_day_(.+)$/)
        if (!m || nonModelKeys.indexOf(m[1]) !== -1) continue
        // Only real limits carry a numeric utilization (seven_day_breakdown is a summary)
        if (data[key] && typeof data[key].utilization === "number")
            u.modelUsage.push({ key: m[1], percent: data[key].utilization || 0 })
    }
    u.hasSonnet = !!data.seven_day_sonnet
    u.hasOpus = !!data.seven_day_opus
    u.sonnet = u.hasSonnet ? num(data.seven_day_sonnet.utilization) : 0
    u.opus = u.hasOpus ? num(data.seven_day_opus.utilization) : 0
    u.extra = parseExtra(data.extra_usage)
    return u
}

// "max_20x" -> "Max 20x", "pro" -> "Pro"; the subscription type when the
// tier is unknown. Accepts the old "default_claude_*" tier names too.
function planName(auth) {
    if (!auth) return ""
    var known = { "pro": "Pro", "max_5x": "Max 5x", "max_20x": "Max 20x" }
    var tier = String(auth.planTier || "").replace(/^default_claude_/, "")
    if (known[tier]) return known[tier]
    var sub = String(auth.subscriptionType || "")
    if (sub) return sub.charAt(0).toUpperCase() + sub.slice(1)
    if (tier) return tier.replace(/_/g, " ").replace(/\b\w/g, function(c) { return c.toUpperCase() })
    return ""
}

// A stable fingerprint of the current sign-in from `claude auth status --json`
// (never from Claude Code's sign-in files). Signed out is "out", no auth
// object is ""; a successful re-login (Reload session) changes loginExpiresAt
// and/or the account or plan fields, so comparing fingerprints notices it
// even while the widget stays signed in.
function authFingerprint(auth) {
    if (!auth || typeof auth !== "object") return ""
    if (!auth.loggedIn) return "out"
    var parts = []
    var keys = ["authMethod", "email", "loginExpiresAt", "storedLoginOrganizationUuid",
                "orgId", "organizationUuid", "planTier", "subscriptionType"]
    for (var i = 0; i < keys.length; i++) {
        var v = auth[keys[i]]
        if (v === null || v === undefined || v === "") continue
        parts.push(keys[i] + "=" + String(v))
    }
    return parts.length > 0 ? parts.join("|") : "in"
}

// Line protocol of usage_report.sh:
//   NOCLI                       Claude Code not found (nothing else follows)
//   AUTH <exit> <json>          `claude auth status --json`
//   ERROR <reason>              no private state folder (no data this time)
//   BUSY                        another run held the lock too long
//   UNSAFE <reason>             the run used turns or cost money: stop polling
//   HOOKS <n>                   hook events seen in the run (logged)
//   REPORT <json>               the stream-json assistant line (usage_report)
//   RESULT <json>               the stream-json result line
//   STDERR <text>               claude's error output when it gave no answer
//   STATUS <exit> <cached> <age_s>
function parseRunnerOutput(text) {
    var run = { nocli: false, auth: null, busy: false, error: "", stderr: "", unsafe: "", hooks: 0,
                report: null, result: null, status: null }
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].replace(/\r$/, "")
        var sp = line.indexOf(" ")
        var tag = sp < 0 ? line : line.substring(0, sp)
        var rest = sp < 0 ? "" : line.substring(sp + 1)
        if (tag === "NOCLI") {
            run.nocli = true
        } else if (tag === "AUTH") {
            var sp2 = rest.indexOf(" ")
            var rc = parseInt(sp2 < 0 ? rest : rest.substring(0, sp2))
            var body = sp2 < 0 ? "" : rest.substring(sp2 + 1)
            // A login profile or a warning may print before the JSON
            var brace = body.indexOf("{")
            var data = null
            try { data = brace < 0 ? null : JSON.parse(body.substring(brace)) } catch (e) { data = null }
            run.auth = { rc: isNaN(rc) ? -1 : rc, data: (data && typeof data === "object") ? data : null }
        } else if (tag === "BUSY") {
            run.busy = true
        } else if (tag === "ERROR") {
            run.error = rest || "unknown"
        } else if (tag === "STDERR") {
            run.stderr = rest
        } else if (tag === "UNSAFE") {
            run.unsafe = rest || "unknown"
        } else if (tag === "HOOKS") {
            run.hooks = parseInt(rest) || 0
        } else if (tag === "REPORT" || tag === "RESULT") {
            var obj = null
            try { obj = JSON.parse(rest) } catch (e2) { obj = null }
            if (tag === "REPORT") run.report = obj; else run.result = obj
        } else if (tag === "STATUS") {
            var p = rest.split(" ")
            run.status = { exit: parseInt(p[0]), cached: p[1] === "1", age: parseInt(p[2]) || 0 }
        }
    }
    return run
}

// Matched only against a failed run's output, never the /usage text itself
// (its tips are free-form). No bare status codes: it has request counts.
var AUTH_FAILURE = /authentication_failed|authentication failed|oauth token (has )?expired|invalid bearer/i
// Claude Code's own phrases for a rate-limited usage fetch, never a bare
// "rate limit"
var RATE_LIMITED = /rate limited until|last-known usage/i
// An older claude rejecting a flag or command
var CLI_TOO_OLD = /unknown option|error: unknown|unknown command/i

function resultText(run) {
    var parts = []
    if (run.result) {
        if (typeof run.result.result === "string") parts.push(run.result.result)
        if (Array.isArray(run.result.errors)) parts.push(run.result.errors.join(" "))
    }
    if (run.report && typeof run.report.local_command_source === "string") parts.push(run.report.local_command_source)
    return parts.join("\n")
}

// One state for the widget:
//   ok              usage in .usage
//   nocli           Claude Code not installed
//   signedout       .reason "time_limit" when the sign-in ran out
//   tooold          Claude Code without usage_report (or auth status), or
//                   one that rejects a flag
//   unsafe          the run used turns or money: stop polling (.reason)
//   busy            no data this time, nothing changed
//   network         timeout / no report / no state folder: keep the cache
//   unavailable     report without (rate) limits: keep the cache
//   ratelimited     Claude Code says the usage fetch is rate limited
//   tokenerror      the sign-in ran out (loginExpiresAt) or authentication
//                   failed: run /login
//   notsubscription signed in without a Claude subscription (API key, cloud)
// .auth carries email/plan/authMethod whenever auth status answered.
function interpretRun(run, nowMs) {
    var out = { state: "network", reason: "", usage: null, account: null, exit: run.status ? run.status.exit : -1,
                cached: !!(run.status && run.status.cached) }
    if (run.nocli) { out.state = "nocli"; return out }
    if (!run.auth) { out.state = "network"; out.reason = "no auth line"; return out }

    var a = run.auth.data
    if (a) out.account = { email: a.email ? String(a.email) : "", plan: planName(a),
                           authMethod: a.authMethod ? String(a.authMethod) : "", loggedIn: !!a.loggedIn }
    if (!a) {
        var arc = run.auth.rc
        if (arc === 124 || arc === 137 || arc === 143) {
            // auth status timed out: nothing known about the sign-in
            out.state = "network"
            out.reason = "auth status timed out (exit " + arc + ")"
        } else {
            // auth status without JSON: a Claude Code too old to have it
            out.state = "tooold"
            out.reason = "auth status gave no JSON (exit " + arc + ")"
        }
        return out
    }
    var exp = parseIsoMs(a.loginExpiresAt)
    var expired = exp > 0 && exp <= (nowMs || Date.now())
    if (run.auth.rc !== 0 || !a.loggedIn) {
        out.state = "signedout"
        out.reason = expired ? "time_limit" : ""
        return out
    }
    // Signed in, but the sign-in has run out: a re-login is needed
    if (expired) { out.state = "tokenerror"; out.reason = "loginExpiresAt passed"; return out }
    if (run.unsafe) { out.state = "unsafe"; out.reason = run.unsafe; return out }
    if (run.busy) { out.state = "busy"; return out }
    if (run.error) { out.state = "network"; out.reason = run.error; return out }

    // Second line of defence next to the script's own check
    if (run.result && (num(run.result.num_turns) > 0 || num(run.result.total_cost_usd) > 0)) {
        out.state = "unsafe"
        out.reason = "turns=" + num(run.result.num_turns) + " cost=" + num(run.result.total_cost_usd)
        return out
    }

    var exit = run.status ? run.status.exit : -1
    var isError = !!(run.result && run.result.is_error)
    // Error output only: a failed result's text and claude's stderr
    var failText = (isError || exit !== 0 ? resultText(run) + "\n" : "") + (run.stderr || "")
    if (exit === 124 || exit === 137 || exit === 143) { out.state = "network"; out.reason = "timeout"; return out }
    if (AUTH_FAILURE.test(failText)) { out.state = "tokenerror"; out.reason = "authentication failed"; return out }

    var hasReport = !!(run.report && run.report.usage_report)
    if (!hasReport) {
        if (CLI_TOO_OLD.test(run.stderr || "")) { out.state = "tooold"; out.reason = run.stderr; return out }
        if (RATE_LIMITED.test(failText)) { out.state = "ratelimited"; return out }
        // An assistant line from /usage without usage_report: an older Claude Code
        if (run.report && !Object.prototype.hasOwnProperty.call(run.report, "usage_report") && exit === 0 && !isError) {
            out.state = "tooold"
            out.reason = "no usage_report"
            return out
        }
        out.state = "network"
        out.reason = "no report (exit " + exit + (run.stderr ? ", " + run.stderr : "") + ")"
        return out
    }

    var report = run.report.usage_report
    if (!report.rate_limits) {
        // A sign-in without a subscription has no limits; otherwise Claude
        // Code could not fetch them this time: keep the cache, try again.
        out.state = out.account && out.account.authMethod && out.account.authMethod !== "claude.ai"
            ? "notsubscription" : "unavailable"
        out.reason = "rate_limits null"
        return out
    }
    var usage = parseUsageReport(report)
    if (!usage) {
        out.state = RATE_LIMITED.test(resultText(run)) ? "ratelimited" : "unavailable"
        out.reason = "limits null"
        return out
    }
    out.state = "ok"
    out.usage = usage
    return out
}

// ---------------------------------------------------------------------------
// OpenCode Go usage: `opencode api experimental.usage.limits`
//
// Line protocol of contents/scripts/opencode_usage.sh:
//   NOCLI                       OpenCode not found
//   CLI <path>                  where OpenCode was found
//   LIMITS <json>               the whole response on one line
//   SIGNEDOUT                   the response has data: null
//   ERROR <reason>              the call failed, timed out or gave no JSON
//   STATUS <exit code>          exit status of the opencode call
//
// The response (opencode v2.6.4, 2026-12-19):
//   {"location": {...}, "data": null | {
//       "workspace": {"id": ..., "name": ..., "usageURL": ...},
//       "go": {"rolling": M, "weekly": M, "monthly": M} | missing,
//       "budgets": [{"id", "limit", "spent", ..., "resetsAt"}]
//   }}
// M = {"percent": 0..100, "limited": bool, "resetsAt": ms since epoch}.
// Money.USD is a plain JSON number (USD); budgets are parsed defensively.
// parseOpenCodeRun() returns:
//   {state: "nocli"|"signedout"|"nogo"|"ok"|"error", cliPath, cliVersion,
//    workspaceId, workspaceName, usageUrl, rolling, weekly, monthly, budgets: [{id, limitUsd, spentUsd,
//    percent, resetsAt}], error}
// with percents clamped to 0..100 and missing/garbage fields defaulted.
// ---------------------------------------------------------------------------

function opencodeClampPercent(v) {
    var n = num(v)
    if (n < 0) n = 0
    if (n > 100) n = 100
    return n
}

function opencodeUsd(v) {
    if (v && typeof v === "object") {
        if (typeof v.amount === "number") return num(v.amount)
        if (typeof v.value === "number") return num(v.value)
        if (typeof v.usd === "number") return num(v.usd)
        return 0
    }
    return num(v)
}

function opencodeMeter(m) {
    if (!m || typeof m !== "object" || Array.isArray(m)) return null
    return {
        percent: opencodeClampPercent(m.percent),
        limited: !!m.limited,
        resetsAt: parseIsoMs(m.resetsAt)
    }
}

function opencodeBudget(b) {
    if (!b || typeof b !== "object" || Array.isArray(b)) return null
    var limit = opencodeUsd(b.limit)
    var spent = opencodeUsd(b.spent)
    var percent = limit > 0 ? opencodeClampPercent(spent / limit * 100) : 0
    return {
        id: (b.id === null || b.id === undefined) ? "" : String(b.id),
        limitUsd: limit,
        spentUsd: spent,
        percent: percent,
        resetsAt: parseIsoMs(b.resetsAt)
    }
}

function parseOpenCodeRun(text) {
    var out = { state: "error", cliPath: "", cliVersion: "", workspaceId: "",
                workspaceName: "", usageUrl: "",
                rolling: null, weekly: null, monthly: null, budgets: [], error: "" }
    var lines = String(text === null || text === undefined ? "" : text).split("\n")
    var nocli = false, signedout = false, haveLimits = false, limitsText = ""
    var hasStatus = false, statusExit = 0
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].replace(/\r$/, "")
        var sp = line.indexOf(" ")
        var tag = sp < 0 ? line : line.substring(0, sp)
        var rest = sp < 0 ? "" : line.substring(sp + 1)
        if (tag === "NOCLI") {
            nocli = true
        } else if (tag === "CLI") {
            out.cliPath = rest
        } else if (tag === "VERSION") {
            out.cliVersion = rest
        } else if (tag === "LIMITS") {
            haveLimits = true
            limitsText = rest
        } else if (tag === "SIGNEDOUT") {
            signedout = true
        } else if (tag === "ERROR") {
            out.error = rest || "unknown error"
        } else if (tag === "STATUS") {
            var code = parseInt(rest.split(" ")[0])
            hasStatus = true
            statusExit = isNaN(code) ? -1 : code
        }
    }
    if (nocli) { out.state = "nocli"; out.error = ""; return out }
    if (out.error) { out.state = "error"; return out }
    if (hasStatus && statusExit !== 0) {
        out.state = "error"
        out.error = (statusExit === 124 || statusExit === 137 || statusExit === 143)
            ? "timeout" : "exit " + statusExit
        return out
    }
    if (signedout) { out.state = "signedout"; return out }
    if (!haveLimits) { out.state = "error"; out.error = "no result"; return out }

    var parsed = null
    try { parsed = JSON.parse(limitsText) } catch (e) { parsed = null }
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        out.state = "error"
        out.error = "invalid limits JSON"
        return out
    }
    if (parsed.data === null || parsed.data === undefined) {
        out.state = "signedout"
        return out
    }
    var data = parsed.data
    if (typeof data !== "object" || Array.isArray(data)) {
        out.state = "error"
        out.error = "invalid limits data"
        return out
    }

    var ws = data.workspace
    if (ws && typeof ws === "object" && !Array.isArray(ws)) {
        if (ws.id !== null && ws.id !== undefined) out.workspaceId = String(ws.id)
        if (ws.name !== null && ws.name !== undefined) out.workspaceName = String(ws.name)
        var url = ws.usageURL !== undefined ? ws.usageURL : ws.usageUrl
        if (url !== null && url !== undefined) out.usageUrl = String(url)
    }
    if (Array.isArray(data.budgets)) {
        for (var j = 0; j < data.budgets.length; j++) {
            var budget = opencodeBudget(data.budgets[j])
            if (budget) out.budgets.push(budget)
        }
    }

    var go = data.go
    if (!go || typeof go !== "object" || Array.isArray(go)) {
        out.state = "nogo"
        return out
    }
    out.rolling = opencodeMeter(go.rolling)
    out.weekly = opencodeMeter(go.weekly)
    out.monthly = opencodeMeter(go.monthly)
    out.state = "ok"
    return out
}

// ---------------------------------------------------------------------------
// OpenCode per-model token stats: `opencode stats --json --days 0 --models`
//
// Line protocol of contents/scripts/opencode_usage.sh stats mode:
//   NOCLI                       OpenCode not found
//   STATS <json>                the whole response on one line
//   ERROR <reason>              the call failed, timed out or gave no JSON
//   STATUS <exit code>          exit status of the opencode call
//
// The response (opencode v2.6.4, 2026-12-19):
//   {"range": {...}, "models": [{"model": {"id", "providerID", "variant"},
//    "steps", "tokens": {"input", "output", "reasoning",
//    "cache": {"read", "write"}}, "cost"}]}
// Variants of the same providerID/modelID are merged. Each returned row is
// {name, provider, input, output, total}; `total` is input + output +
// reasoning (cache reads/writes are excluded, matching the Claude Code token
// scan, whose cache columns are 0).
// ---------------------------------------------------------------------------
function parseOpenCodeStats(text) {
    var out = []
    if (text === null || text === undefined) return out
    var raw = String(text)
    var lines = raw.split("\n")
    var jsonText = ""
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].replace(/\r$/, "")
        var sp = line.indexOf(" ")
        var tag = sp < 0 ? line : line.substring(0, sp)
        var rest = sp < 0 ? "" : line.substring(sp + 1)
        if (tag === "STATS") jsonText = rest
        else if (tag === "NOCLI" || tag === "ERROR") return out
    }
    if (jsonText === "") {
        var trimmed = raw.trim()
        if (trimmed.charAt(0) === "{") jsonText = trimmed
        else return out
    }
    var parsed = null
    try { parsed = JSON.parse(jsonText) } catch (e) { return out }
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return out
    var models = Array.isArray(parsed.models) ? parsed.models : []
    var byKey = {}
    for (var j = 0; j < models.length; j++) {
        var entry = models[j]
        if (!entry || typeof entry !== "object" || Array.isArray(entry)) continue
        var model = entry.model
        if (!model || typeof model !== "object" || Array.isArray(model)) continue
        var id = model.id === null || model.id === undefined ? "" : String(model.id)
        if (id === "") continue
        var provider = model.providerID === null || model.providerID === undefined ? "" : String(model.providerID)
        var tokens = entry.tokens && typeof entry.tokens === "object" && !Array.isArray(entry.tokens)
            ? entry.tokens : {}
        var input = num(tokens.input)
        var output = num(tokens.output)
        var reasoning = num(tokens.reasoning)
        var key = provider + "\u0000" + id
        var row = byKey[key]
        if (!row) {
            row = { name: id, provider: provider, input: 0, output: 0, total: 0 }
            byKey[key] = row
            out.push(row)
        }
        row.input += input
        row.output += output
        row.total += input + output + reasoning
    }
    return out
}

// ---------------------------------------------------------------------------
// Popup cards: the saved order and visibility. An order saved before the
// OpenCode card existed gets it above the trend, installations and links.
// ---------------------------------------------------------------------------
var CARD_IDS = ["account", "usage", "extra", "tokens", "opencode", "trend", "installations", "links"]

function defaultCardOrder() {
    return CARD_IDS.map(function(id) { return { id: id, enabled: true } })
}

function cardOrder(json) {
    var list = []
    try { list = JSON.parse(json || "[]") } catch (e) { list = [] }
    if (!Array.isArray(list)) list = []
    // The old per-model card was folded into the usage card.
    list = list.filter(function(c) { return c && c.id !== "models" })
    if (list.length === 0) return defaultCardOrder()
    var ids = list.map(function(c) { return c.id })
    if (ids.indexOf("opencode") < 0) {
        var at = list.length
        var below = ["trend", "installations", "links"]
        for (var i = 0; i < below.length; i++) {
            var found = ids.indexOf(below[i])
            if (found >= 0 && found < at) at = found
        }
        list.splice(at, 0, { id: "opencode", enabled: true })
    }
    return list
}

// ---------------------------------------------------------------------------
// Widget update check: metadata.json from the fork's GitHub repository
// (raw.githubusercontent.com). Returns the KPlugin.Version string, or "" when
// the text is not valid JSON, is not a metadata object, or has no usable
// version (a 404 page, a truncated download, ...). The caller then retries.
// ---------------------------------------------------------------------------
function parseWidgetMetadataVersion(text) {
    if (text === null || text === undefined) return ""
    var parsed = null
    try { parsed = JSON.parse(String(text)) } catch (e) { return "" }
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return ""
    var plugin = parsed.KPlugin
    if (!plugin || typeof plugin !== "object" || Array.isArray(plugin)) return ""
    if (typeof plugin.Version !== "string") return ""
    var version = plugin.Version.trim()
    return /^\d+\.\d+\.\d+$/.test(version) ? version : ""
}
