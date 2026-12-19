.pragma library

// Sanitised shapes of Claude Code's output (2.1.339, 2026-12-14). Numbers
// only: no e-mail addresses, organisation ids or tokens.

var LIMIT_WEEKLY_ALL = { kind: "weekly_all", group: "weekly", percent: 79, severity: "warning", is_active: true,
                         resets_at: "2026-12-15T16:00:00.011529+00:00", scope: null }
var LIMIT_WEEKLY_FABLE = { kind: "weekly_scoped", group: "weekly", percent: 6, severity: "normal", is_active: false,
                           resets_at: "2026-12-15T16:00:00.011529+00:00",
                           scope: { model: { display_name: "Fable" }, surface: null } }
var LIMIT_SESSION = { kind: "session", group: "session", percent: 14, severity: "normal", is_active: false,
                      resets_at: "2026-12-14T19:00:00+00:00", scope: null }
var LIMIT_SURFACE_OBJ = { kind: "weekly_scoped", group: "weekly", percent: 3, severity: "normal", is_active: false,
                          resets_at: "2026-12-18T10:00:00+00:00", scope: { model: null, surface: { display_name: "Cowork" } } }
var LIMIT_SURFACE_STR = { kind: "weekly_scoped", group: "weekly", percent: 4, severity: "normal", is_active: false,
                          resets_at: null, scope: { surface: "Claude Code" } }
var LIMIT_OPUS = { kind: "weekly_scoped", group: "weekly", percent: 22, severity: "normal", is_active: false,
                   resets_at: "2026-12-15T16:00:00Z", scope: { model: { display_name: "Opus" } } }

var EXTRA_OFF = { is_enabled: false, monthly_limit: null, used_credits: null, utilization: null, currency: null }
var EXTRA_USD = { is_enabled: true, monthly_limit: 5000, used_credits: 1234, utilization: 24.68, currency: "USD" }
var EXTRA_JPY = { is_enabled: true, monthly_limit: 10000, used_credits: 2500, utilization: 25, currency: "JPY" }
var EXTRA_UNLIMITED = { is_enabled: true, monthly_limit: null, used_credits: 320, utilization: null, currency: "EUR" }
var EXTRA_NO_CURRENCY = { is_enabled: true, monthly_limit: 2000, used_credits: 100, utilization: 5, currency: null }

function session() {
    return { total_cost_usd: 0, total_api_duration_ms: 0, total_duration_ms: 6271,
             total_lines_added: 0, total_lines_removed: 0, model_usage: {} }
}

function report(limits, extra) {
    return { session: session(), rate_limits: limits === undefined ? null
             : { limits: limits, extra_usage: extra === undefined ? EXTRA_OFF : extra } }
}

function assistantLine(usageReport) {
    var line = { type: "assistant", message: { role: "assistant", content: [{ type: "text", text: "..." }] },
                 local_command_source: "<local-command-stdout>Current week (all models): 79% used</local-command-stdout>",
                 local_command_run: { command: "usage", args: "" },
                 parent_tool_use_id: null, session_id: "00000000-0000-0000-0000-000000000000",
                 uuid: "00000000-0000-0000-0000-000000000001" }
    if (usageReport !== undefined) line.usage_report = usageReport
    return JSON.stringify(line)
}

function resultLine(opts) {
    opts = opts || {}
    return JSON.stringify({ type: "result", subtype: opts.subtype || "success", is_error: !!opts.isError,
                            num_turns: opts.turns || 0, total_cost_usd: opts.cost || 0,
                            result: opts.text !== undefined ? opts.text : "Current week (all models): 79% used\nLast 24h · 429 requests",
                            duration_ms: 6200, session_id: "00000000-0000-0000-0000-000000000000" })
}

var AUTH_IN = { loggedIn: true, authMethod: "claude.ai", apiProvider: "firstParty",
                loginExpiresAt: "2099-12-26T12:04:46.924Z", email: "user@example.invalid",
                subscriptionType: "max", planTier: "max_20x" }
var AUTH_OUT = { loggedIn: false, authMethod: "none", apiProvider: "firstParty", loginExpiresAt: null }
var AUTH_OUT_EXPIRED = { loggedIn: false, authMethod: "claude.ai", loginExpiresAt: "2020-01-01T00:00:00Z" }
var AUTH_APIKEY = { loggedIn: true, authMethod: "api_key", apiProvider: "firstParty" }

function authLine(rc, obj) { return "AUTH " + rc + " " + JSON.stringify(obj) }

function runnerOutput(parts) { return parts.join("\n") + "\n" }

// OpenCode Go usage (opencode v2.6.4, `opencode api experimental.usage.limits`).
// Sanitised: id "org_000", no real workspace URL or directory.
var OPENCODE_OK = {
    location: { directory: "/home/user" },
    data: {
        workspace: { id: "org_000", name: "Personal",
                     usageURL: "https://opencode.ai/console/org_000/activity/overview" },
        go: {
            rolling: { percent: 4, limited: false, resetsAt: 1797701695000 },
            weekly: { percent: 2, limited: false, resetsAt: 1797811200000 },
            monthly: { percent: 1, limited: true, resetsAt: 1800326661000 }
        },
        budgets: [
            { id: "bud_1", limit: 10.5, spent: 2.625, scope: "each", per: "set", coverage: "all",
              models: [], vendors: [], picked: true, shared: false, resetsAt: 1800326661000 }
        ]
    }
}
var OPENCODE_SIGNEDOUT = { location: { directory: "/home/user" }, data: null }
var OPENCODE_NOGO = {
    location: { directory: "/home/user" },
    data: {
        workspace: { id: "org_000", name: "Personal",
                     usageURL: "https://opencode.ai/console/org_000/activity/overview" },
        budgets: [
            { id: "bud_2", limit: 5, spent: 6, resetsAt: 1800326661000 },
            null, "junk",
            { id: "bud_zero", limit: 0, spent: 1 }
        ]
    }
}
var OPENCODE_CLAMP = {
    data: {
        workspace: { name: "Team", usageUrl: "https://example.invalid/usage" },
        go: {
            rolling: { percent: 150, limited: 1, resetsAt: 1797701695000 },
            weekly: { percent: -20, limited: 0, resetsAt: "soon" },
            monthly: null
        }
    }
}
function opencodeText(cli, lines) {
    return "CLI " + cli + "\n" + lines.join("\n") + "\n"
}


// OpenCode per-model token stats (`opencode stats --json --days 0 --models`).
// Sanitised shape: variants of one provider/model are merged by the parser.
var OPENCODE_STATS = {
    range: { from: 1797656400000, to: 1797695483114 },
    models: [
        { model: { id: "deepseek-v4.1-flash", providerID: "opencode-go", variant: "default" }, steps: 10,
          tokens: { input: 100, output: 20, reasoning: 30, cache: { read: 5, write: 1 } }, cost: 0 },
        { model: { id: "opus", providerID: "claude-agent", variant: "medium" }, steps: 2,
          tokens: { input: 10, output: 5, reasoning: 2, cache: { read: 1, write: 0 } }, cost: 0 },
        { model: { id: "opus", providerID: "claude-agent", variant: "default" }, steps: 1,
          tokens: { input: 3, output: 4, reasoning: 1, cache: { read: 0, write: 0 } }, cost: 0 },
        { model: { id: "deepseek-v4.1-flash-free", providerID: "opencode", variant: "default" },
          tokens: { input: 7, output: 2, reasoning: 1, cache: { read: 9, write: 0 } }, cost: 0 },
        { model: { id: "gpt-test", providerID: "openrouter" }, tokens: { input: 1, output: 2 } },
        null, "junk", { model: { id: "", providerID: "ignored" }, tokens: { input: 99 } }
    ]
}
function opencodeStatsText(obj) {
    return "STATS " + JSON.stringify(obj === undefined ? OPENCODE_STATS : obj) + "\nSTATUS 0\n"
}

// The old usage API shape (custom base URL)
var OAUTH_USAGE = {
    five_hour: { utilization: 14.0, resets_at: "2025-11-29T19:00:00+00:00" },
    seven_day: { utilization: 89.0, resets_at: "2025-12-01T19:00:00+00:00" },
    seven_day_sonnet: { utilization: 31.0, resets_at: "2025-12-01T19:00:00+00:00" },
    seven_day_opus: null,
    seven_day_oauth_apps: { utilization: 1 },
    seven_day_breakdown: { surfaces: [] },
    extra_usage: { is_enabled: true, monthly_limit: 5000, used_credits: 250, currency: "GBP", decimal_places: 2,
                   user_disabled: false, disabled_reason: null }
}
var OAUTH_USAGE_LIMITS = {
    five_hour: { utilization: 20, resets_at: "2025-11-29T19:00:00+00:00" },
    seven_day: { utilization: 50, resets_at: "2025-12-01T19:00:00+00:00" },
    limits: [
        { kind: "session", percent: 20, severity: "normal", is_active: true, resets_at: "2025-11-29T19:00:00+00:00" },
        { kind: "weekly_all", percent: 50, severity: "warning", is_active: false, resets_at: "2025-12-01T19:00:00+00:00" },
        { kind: "weekly_scoped", percent: 7, severity: "normal", is_active: false, resets_at: "2025-12-02T19:00:00+00:00",
          scope: { model: { display_name: "Sonnet" } } }
    ],
    extra_usage: { is_enabled: false, monthly_limit: 5000, used_credits: 5000, currency: "USD",
                   user_disabled: false, disabled_reason: "out_of_credits" }
}
