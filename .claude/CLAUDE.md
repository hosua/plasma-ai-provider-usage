# AI Usage Widget - Development Guide

## Project Overview

This is a KDE Plasma 6 widget that displays Claude Code usage statistics (session and weekly limits) in the taskbar, optionally alongside OpenCode Go usage (rolling/weekly/monthly limits).

## Architecture

The widget is **pure QML** plus one shell script:

1. **Usage and account**: `contents/scripts/usage_report.sh` asks Claude Code itself. It runs `claude auth status --json` (sign-in, e-mail, plan) and, when signed in, `claude -p "/usage" --output-format stream-json` with hooks, MCP servers, project settings and transcripts off, and prints a line protocol (`NOCLI`, `CLI`, `AUTH`, `ERROR`, `BUSY`, `UNSAFE`, `HOOKS`, `REPORT`, `RESULT`, `STDERR`, `STATUS`). Reports are shared for 60 s under a flock in `$XDG_RUNTIME_DIR/claude-usage-widget/` (must be a mode-700 folder of the user, not a link), keyed by a hash of the config folder and the account; a timeout or signal never writes the cache. Every claude call (lookup, auth status, --version, /usage) runs from the runtime folder with the auto-updater, telemetry, error reporting and bug command off, under a timeout. `which` mode is the CLI lookup `cliChecker` uses, so both agree. `contents/ui/usageparse.js` (`.pragma library`) parses that output and the report into one normalised object; `main.qml` applies it (`handleUsageRun()`, `applyUsage()`).
2. **Never read Claude Code's sign-in files.** No `.credentials.json`, no `.claude.json`, no OAuth token, no `/api/oauth/usage` with a token: Anthropic does not allow third-party tools to use or intermediate Claude.ai credentials. Use `claude auth status` and `claude -p "/usage"`. `XMLHttpRequest` is only used for the custom usage endpoint (base URL + API key).
3. **Config folder**: the `credentialsPath` setting ("Claude config folder") is only handed to the `claude` processes as `CLAUDE_CONFIG_DIR` and used for the `projects/` token-stats scan. Build commands with the helpers in `main.qml` (`claudeDirExpr()`, `claudeDirEnvPrefix()`), which fall back to `${CLAUDE_CONFIG_DIR:-$HOME/.claude}`. A trailing `.credentials.json` in an old value is stripped. User-supplied paths must go through `shQuotePath()`.
4. **Runner commands are constant**: `usagePollCmd`, `usageForceCmd`, `usageAuthCmd` in `main.qml` change only with the folder and proxy settings. `usageRunner` is a one-shot DataSource (interval 0) with an in-flight guard; `authWatcher` is polled only while signed out and changes state through `Qt.callLater` (#32). **Reload session** (`reloadSession()`): both popups show an icon-only button (`canReloadSession`: `claudeAuthMethod === "claude.ai"`, no custom `baseUrl`, not signed out/missing CLI; `AbstractButton.IconOnly`, text kept for accessibility, tooltip with name + explanation; disabled while `reloadSessionDisabled`). A click clears the baseline, sets `reloginTerminalPending`, starts the 5-min `reloginWatchTimer` and a 5-s `reloginOpenTimer`, and activates `reloginWatcher` (`usageAuthCmd` every 5 s). `reloginWatcher.onNewData` returns early when `!reloginWatchActive` or `auth.rc !== 0`/not logged in. The first valid auth delivery sets the baseline and opens `claude auth login` (no logout) via `Qt.callLater(openReloginTerminal())`; the open timer opens it after 5 s if none arrives, exactly once per click, then locks the button for 10 s (`reloginOpenLockTimer`) to stop double launches. If a usage run is in flight, a change leaves the baseline unchanged and retries next poll. On each fingerprint change (`UsageParse.authFingerprint()`: `loginExpiresAt`, account, plan), set the baseline to the new value, `markSignedIn()` and `refresh()` (forced report bypasses the shared cache/re-reads the plan) and keep watching until the 5-min window ends, because automatic token refresh also changes `loginExpiresAt`; `refresh()` must not stop the watch. A cancelled login leaves the fingerprint unchanged. `stopReloginWatch()` stops all three timers and clears the state; it is called on watch timeout, sign-out (`Qt.callLater`, #32) and config change; this source never changes its own `connectedSources` from `onNewData`. `claudeAccountId` clears `planName` only when the account changes; an empty plan keeps a known one for the same account. `claudeAuthMethod`/`claudeAuthFingerprint` are updated in `handleUsageRun()` and cleared on sign-out/config change. `usageparse.js` also has `parseWidgetMetadataVersion()` (only `^\d+\.\d+\.\d+$`). Widget update checks read this fork's GitHub `metadata.json` (`https://raw.githubusercontent.com/hosua/plasma-ai-provider-usage/main/metadata.json`) and open https://github.com/hosua/plasma-ai-provider-usage with `xdg-open` (same in `configGeneral.qml`); the original KDE Store product 2331316/knewstuff path is gone.
5. **Cache**: `CacheStore.qml` keeps the last usage data in LocalStorage (SQLite), loaded through a Loader because the module can be missing (Debian/Ubuntu); without it the hidden `usageCache` config entry is used. Never write it with a shell command — see `AGENTS.md` on constant executable commands.
6. **OpenCode Go (second provider)**: `contents/scripts/opencode_usage.sh` runs `opencode api experimental.usage.limits` and (in `stats` mode) `opencode stats --json --days 0 --models` (CLI only, never reads OpenCode auth/credential files or calls its HTTP API with a token) and prints `NOCLI` / `CLI <path>` / `LIMITS <json>` / `SIGNEDOUT` / `STATS <json>` / `ERROR <msg>` / `STATUS <n>`. It has `poll`, `poll-quick` (skips the `$SHELL -ic` lookup, which otherwise takes priority over plasmashell's `PATH`; used for NOCLI re-checks), `stats` and `which` modes, keeps its stderr temp file in a private mode-700 `$XDG_RUNTIME_DIR/opencode-usage-widget` (else `/tmp/opencode-usage-widget-<uid>`) folder, and sanitises/redacts every raw error line. `contents/ui/OpenCodeProvider.qml` (instantiated once in `main.qml`, exposed as `root.opencode`) uses `runState` (not `state`), owns one declared one-shot executable DataSource for polling (interval 0, `connectedSources: []`, connected per run and disconnected + watchdog stopped in `onNewData`, 120 s watchdog longer than the script's worst case) with the constant commands `usageCmd` / `usageQuickCmd`, and a second one-shot DataSource for `statsCmd` (`opencode stats --json --days 0 --models`, exposed as `tokenStats` via `parseOpenCodeStats()`). There is no separate OpenCode settings tab or enable switch: it uses the shared `refreshInterval` (minutes) for usage polling (back-off may only slow retries: `nocli` at least 10 min with `poll-quick`, `signedout`/`nogo` at least 5 min), the shared panel icon, shared notifications (via `root.sendNotification`) and shared `processVisibility` (with `opencodeProcessChecker`). Its token-stats Timer also uses `refreshInterval`. The poll also prints `VERSION x.y.z` (`cliVersion`). It keeps a weekly-usage trend history (`usageSamples`, 15-min samples, 7 days, per workspace, in CacheStore with the hidden `opencodeSamples` config entry as fallback). Popup cards are ordered by `cardOrder()` in `usageparse.js` (includes the `opencode` card: account block + Go card); `root.trendSeries` and `root.installationGroups` feed the trend and versions cards. It parses with `parseOpenCodeRun()`, exposes `configured`, `hasUsage` (configured and at least one meter/budget), rolling/weekly/monthly percent/resetsAt/limited, budgets, workspaceName, usageUrl, errorMsg, `isStale` and `lastUpdated`; `configured` is true only for `runState === "ok"` with the CLI found (a `nogo` account counts as no usage). Refresh triggers a full poll and token-stats refresh.
7. **Provider visibility / no usage**: `claudeHasUsage` is true when Claude has loaded usage (`claudeUsageData` from a successful report or fresh cache, with no CLI missing/signed out on the CLI path; custom `baseUrl` needs no CLI) or `hasTokenError` (re-login required). States that count as no usage: not installed, signed out, `notsubscription`, no data/error before any usage, and (for OpenCode) `nocli`/`signedout`/`nogo`/error or state `ok` with no meters/budgets; `opencodeHasUsage = root.opencode.hasUsage`. A provider with no usage is hidden everywhere (panel icon/meters/error text, popup cards, tooltip). Pending states (Claude: no data/token error, not signed out/missing CLI, and (isLoading || !cliChecked || legacy cache read pending); OpenCode: `!hasPolled`) keep the neutral message away: Claude keeps its old loading look (icon/meters), OpenCode draws nothing. `claudeReLoginOnly` (`hasTokenError && !claudeUsageData`) shows Claude's icon + Re-login required error only (no meters/usage card) and "Re-login required" in the tooltip; `claudeMeterShown = claudeUsageData || claudePending` gates Claude meters/cards. When every provider has settled to no usage (`noProviderUsage`), the panel shows only the generic widget icon (`claude-usage-widget.svg`), both popups show the neutral "No provider with usage found…" message and the tooltip does too. Real errors on a provider with usage (stale network error, rate limit, unsafe/too-old with data, Claude re-login) stay visible. Shared `processVisibility` applies per provider (Claude `claudeRunning`, OpenCode `opencodeRunning`): `hide_usage` keeps that provider's icon and hides meters when not running; `fully_hidden` hides its group then, and `processHidden` hides the widget when a provider has usage but none is shown. Shared `panelIcon` picks `opencode.svg`/`opencode-tile.svg` for OpenCode. Panel-meter checkboxes on the Panel tab are grouped by provider (Claude: `showSession`, `showWeekly`, `hideModelLimits` (model limits show by default); OpenCode: `opencodeShowRolling/Weekly/Monthly`) and control panel, tooltip and popup rows. Panel/tooltip read `root.opencodeMeters`; full popup rows use `ModelRow`/`opencodeMeterNote`. FullView's Claude usage card is also a compact `ModelRow` card (Session, Weekly, per-model limits, Today) and the separate models card is gone (`models` removed from card-order lists and ignored if saved); width is fixed at 22/26 grid units, cards use mediumSpacing padding, long text elides with `Layout.minimumWidth: 0`, footer puts update pills above the status/Refresh row. Root `tokenStatsAll` merges Claude `tokenStats` with `opencode.tokenStats`, each only when that provider has usage. Tooltip heading/title is always `AI Usage`. CompactView primary-provider-only mode (`primaryProviderOnly`, `primaryProvider`) hides non-primary panel groups until hover/`root.expanded` (300 ms leave Timer); if the primary has no panel content (no usage or process-hidden) the other provider with content stays visible, and with no usage the generic icon shows.
8. **UI**: Standard Plasma/Kirigami components

## Key Files

- `contents/ui/main.qml` - Widget logic: runner wiring, states, cache, timers, notifications, provider visibility, classic popup
- `contents/ui/OpenCodeProvider.qml` - OpenCode Go poller, parser result and alerts (non-visual provider)
- `contents/ui/usageparse.js` - Parses the runner output, the usage report, the custom endpoint's response and `parseOpenCodeRun()`
- `contents/scripts/usage_report.sh` - Runs `claude auth status` and `claude -p "/usage"`
- `contents/scripts/opencode_usage.sh` - Runs `opencode api experimental.usage.limits` for OpenCode Go (`poll`, `poll-quick`, `which`)
- `contents/ui/CompactView.qml` - Panel (ring / text / bar / segments), Claude and OpenCode groups, primary-provider-only hover reveal. `panelSize` scales heights only (icon, gauges, numbers; large = gauges as tall as the icon); `panelSpacing` scales gaps
- `contents/ui/UsageRing.qml` - Progress ring; its `Shape` (CurveRenderer) lives in a `Loader` active only while the ring is visible with size > 0 (avoids Qt 6.8 CurveRenderer not drawing a Shape first laid out hidden)
- `contents/ui/FullView.qml` - Card popup (the classic popup is in `main.qml`), Claude cards and OpenCode Go card
- `contents/ui/Tooltip.qml` - Panel hover tooltip (`PlasmoidItem.toolTipItem`): provider sections with icon/name headers, one metric per line, percentage colours matching the meters
- `contents/ui/config*.qml` - Settings tabs (General, Panel, Popup, Account); `contents/config/config.qml` lists them
- `contents/ui/CacheStore.qml` - Usage cache in LocalStorage
- `contents/ui/Translations.qml` - All UI strings, 15 languages
- `contents/icons/claude-usage-widget.svg` - Widget icon (generic AI sparkle in a gauge); copied to the user's hicolor theme at load
- `contents/icons/claude.svg` - Claude logo (orange #D97757)
- `contents/icons/opencode.svg`, `opencode-tile.svg` - OpenCode panel/ring icons
- `tests/` - `parse_test.qml`, `runner_test.sh` (with `fake-claude.sh` and `opencode_runner_test.sh`/`fake-opencode.sh`)
- `contents/config/main.xml` - Configuration schema (including `opencode*` settings)
- `install.sh` - Installation script

## The /usage run

```
cd "$XDG_RUNTIME_DIR" && DISABLE_AUTOUPDATER=1 ENABLE_CLAUDEAI_MCP_SERVERS=false \
DISABLE_TELEMETRY=1 DISABLE_ERROR_REPORTING=1 DISABLE_BUG_COMMAND=1 \
nice -n 10 timeout -k 5 60 claude -p "/usage" --output-format stream-json --verbose \
  --no-session-persistence --settings '{"disableAllHooks":true}' --setting-sources user \
  --strict-mcp-config --safe-mode --include-hook-events </dev/null
```

Never drop the hook, MCP, persistence or setting-source flags; `tests/fake-claude.sh` fails a run without them. Do **not** set `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` (the script unsets it): with it, Claude Code 2.1.339 returns `limits: null` unless another run fetched the limits a few minutes earlier, and it saves no measurable time. About 6 s, 180 MB, 6 s CPU per run: hence the 3-minute interval floor and the shared report. If a result shows `num_turns > 0` or `total_cost_usd > 0`, the script prints `UNSAFE`, leaves a marker that blocks polls, and the widget stops polling.

## Report Structure

The assistant line carries a top-level `usage_report` (experimental in Claude Code, parse defensively):

```json
{
  "session": {"total_cost_usd": 0, "...": "the run's own stats, not the 5-hour limit"},
  "rate_limits": {
    "limits": [
      {"kind": "weekly_all", "group": "weekly", "percent": 79, "severity": "warning", "is_active": true,
       "resets_at": "2026-12-15T16:00:00.011529+00:00", "scope": null},
      {"kind": "weekly_scoped", "group": "weekly", "percent": 6, "severity": "normal", "is_active": false,
       "resets_at": "...", "scope": {"model": {"display_name": "Fable"}, "surface": null}}
    ],
    "extra_usage": {"is_enabled": false, "monthly_limit": null, "used_credits": null, "utilization": null, "currency": null}
  }
}
```

- Classify on `kind` (`session`, `weekly_all`, anything else is a model/surface row), never on the label. `scope.surface` is an object with `display_name` (a string is accepted too).
- No `session` row: the 5-hour window has not started (0%, "Not started", no reset, no alert).
- `rate_limits` or `limits` null: no data this time, keep the cache (or "not a subscription" when `authMethod` isn't `claude.ai`). "Re-login required" only for a past `loginExpiresAt` or an authentication failure in a failed run. Rate limited only on Claude Code's own phrases ("rate limited until", "last-known usage"), never a bare "rate limit" (the /usage text has tips).
- Rows with only a `kind` (e.g. `team_weekly`) get a readable label and `scope: ""`, and stay out of `knownModels`.
- `monthly_limit` null with extra usage on: no cap ("Unlimited"). No `decimal_places`: 2, or 0 for zero-decimal currencies.
- Signed out, `claude -p` still exits 0 but prints no `usage_report`: check `claude auth status` first (exit 1, `loggedIn: false`).

## Plan Tiers

From `claude auth status --json` `planTier`:

- `pro` → "Pro"
- `max_5x` → "Max 5x"
- `max_20x` → "Max 20x"
- otherwise the capitalised `subscriptionType`

## Testing

1. Parser: `QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/parse_test.qml`
2. Runner: `sh tests/runner_test.sh`
3. Install: `./install.sh` (restarts a running Plasma session without restarting the script; pass `--no-restart` to skip the restart and print the manual hint)
4. Check logs: `journalctl --user -f | grep -i claude`

## Common Issues

- **StandardPaths not working**: Use `$HOME` environment variable instead
- **"Hide when Claude is not running" flickers**: `processChecker` must ignore the widget's own `claude` runs (filtered by arguments, and ignored while `usageRunInFlight` and for 10 s after). It runs in every visibility mode: `claudeProcessRunning` drives the 30-minute idle rate (`usageIntervalMs`)
- **Widget not updating**: run `sh contents/scripts/usage_report.sh force` by hand (prints the e-mail on the AUTH line)
- **plasmashell memory keeps growing**: look for an executable command whose text changes between runs (see `AGENTS.md`)

## Publishing

To publish to KDE Store:
1. Create a `.plasmoid` package: `zip -r claude-usage-widget.plasmoid metadata.json contents/`
2. Upload to https://store.kde.org/
