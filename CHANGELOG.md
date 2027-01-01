# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **Size** and **Spacing** settings (Small, Medium, Large) on the Panel tab. Size changes the height of the icon, gauges and numbers without changing gauge widths; Spacing changes the gaps between gauges and providers.

### Changed

- Large (the default) makes the Segments and Bar gauges as tall as the icon.
- Segments style: unused parts are white (the theme's text colour) and each segment fills gradually with its 20% step instead of lighting all at once. With Show remaining the colours invert, so the white part is what is left and the status colour is what has been used.
- New widget icon: a generic AI sparkle inside a usage gauge instead of the Claude logo.

### Fixed

- With "Scrollable content" on, the panel popup no longer collapses to its header and footer: loading content does not shrink it any more, and in a panel it keeps a minimum height that shows the cards. A popup already saved at such a size recovers by itself.
- Ring style: rings no longer overlap after Plasma starts with a smaller panel size; the arcs are redrawn when the ring is resized.
- Per-model weekly limits (e.g. Fable) now show in the panel, popup and tooltip as soon as Claude reports them, without ticking a setting first. Unticking a model on the Panel tab hides it (`hideModelLimits` replaces `showModelLimits`).
- Model limit rows always show their reset countdown, also when it matches the weekly reset, and a tooltip row without a countdown no longer spreads its label and value apart.

### Changed

- **Popup layout**: the OpenCode Go card is now a card in the popup order, above the 7-day trend and the CLI versions, which are at the bottom. It can be moved or hidden on the Popup tab; a saved order without it gets it in that place. Its **Usage page** button moved into the card header.

### Added

- **Claude usage page button** in the Claude Code card header (not shown with a custom base URL).
- **OpenCode account block** above the OpenCode Go card: workspace name and plan. The OpenCode CLI reports no e-mail.
- **OpenCode in the 7-day trend**: a second line for OpenCode Go weekly usage, with a legend. Its history starts when this version first runs.
- **OpenCode CLI version** next to Claude Code's in the versions card.
- **Reload session**: both popups add an icon-only **Reload session** button (with a tooltip and accessible text) next to **Refresh** while Claude Code is signed in through claude.ai and no custom base URL is set. A click clears the baseline and starts polling `claude auth status --json` through the runner's constant auth command; the first valid auth check sets the baseline and opens `claude auth login` in a terminal via `Qt.callLater` without logging out first (closing the terminal early cancels safely), or the terminal opens after 5 s if no check arrives, once per click. The button is disabled for 10 s after launching to prevent double launches. The watch runs for up to 5 minutes; on every sign-in fingerprint change (for example `loginExpiresAt` or the account/plan), it updates the baseline, marks signed in and runs a forced report, then keeps watching so automatic token refreshes are picked up too. `refresh()` does not stop the watch, a change during an in-flight run is retried on the next poll, and all timers are stopped with the watch. New strings in all 15 languages.
- **Empty plan handling**: an empty `planTier` no longer clears a known plan for the same account; the plan is cleared only when a different account answers.
- **OpenCode Go (optional second provider)**: `contents/ui/OpenCodeProvider.qml` polls `contents/scripts/opencode_usage.sh` (`opencode api experimental.usage.limits`) on the shared refresh interval (back-off only slows retries) and parses the rolling (5h), weekly and monthly Go limits, USD budgets, workspace name and usage page URL with `parseOpenCodeRun()`. The CLI is the one the user's `$SHELL` runs (plasmashell's `PATH` and the usual folders are fallbacks). It is shown only when it has usage (CLI found, signed in, state `ok` and at least one meter/budget); a `nogo` account counts as no usage.
- **Panel, popup and tooltip for OpenCode**: the panel adds a separator gap, the OpenCode icon (shared panel icon setting: `opencode`/`opencode-tile`, follows "Show icon" and icon size) and rolling/weekly/monthly meters in every panel style (ring, text, bar, segments) using the same components and sizes as Claude's; the card popup adds an OpenCode Go card and the classic popup an equivalent section with percent, bar, reset countdown, "Limited" note, budget rows and a "Usage page" button; the tooltip shows OpenCode in its own section below a separator (icon + "OpenCode" header, then 5h/Weekly/Monthly one per line).
- **Panel checkboxes grouped by provider**: under **Claude** (Session, Weekly and the existing model-limit checkboxes) and **OpenCode** (Rolling (5h), Weekly, Monthly) on the Panel tab; they control the panel meters, tooltip and popup rows. There is no separate OpenCode settings tab: OpenCode follows the shared refresh interval, panel icon, notifications and process visibility, and old saved `opencode*` settings are ignored.
- **No usage, no clutter**: a provider with no usage (not installed, signed out, no subscription/plan or no data) shows nothing at all — no icon, percentages or error text in the panel, and no card/section/tooltip line in the popup. If no provider has usage, the panel shows only the widget's generic icon and the popup shows one neutral message. Real errors on a provider that has usage (cached data with network error, rate limit, Claude's re-login-required state, etc.) remain visible.
- OpenCode notifications at Claude's thresholds (`[50,80,95]` rolling and budgets, `[95]` weekly/monthly) using the shared notifications setting, and an OpenCode process checker (shared `processVisibility`) that excludes the widget's own `opencode api` call.
- **Primary-provider-only panel mode** (`primaryProviderOnly` off by default, `primaryProvider` `"claude"` or `"opencode"`; Panel tab): when enabled, only the selected primary provider's group is shown in the panel (Claude's model and Today meters count as Claude's group). The other provider's icon/meters are revealed while the pointer is over the widget (`MouseArea` hover, with a 300 ms leave delay to avoid flicker as the width changes) or while the popup is expanded. If the selected primary is not shown (no usage or process-hidden), the other shown provider stays visible so the panel is not empty; with no provider usage the generic widget icon is shown. Tooltip and popup are unchanged and still show all shown providers.
- New strings in all 15 languages in `Translations.qml`.
- **Compact card popup and layout fixes**: the card popup's Claude usage section is now one compact card (header with Claude icon and "Claude Code", then ModelRow rows for Session, Weekly, per-model limits and Today) using the same `ModelRow` as the OpenCode Go card, instead of ring cards. The popup is wider (22/26 grid units), all cards have equal left/right padding, long text elides with minimum width 0, fixed label columns are smaller, and the footer keeps update pills on their own rows above a status/Refresh row that cannot overlap. The classic popup's OpenCode section and token rows got the same width constraints.
- **Today's token stats**: the Claude Code scan drops the `<synthetic>` pseudo-model and OpenCode's claude-agent/provider transcript rows (`opencode-go/...`, `opencode/...`, `claude-agent/...`, `...#variant`) to avoid double counting. `opencode_usage.sh` has a new `stats` mode (`opencode stats --json --days 0 --models`), `parseOpenCodeStats()` merges variants into `{name, provider, input, output, total}` (total = input + output + reasoning, cache excluded like the Claude rows), and `OpenCodeProvider` refreshes them on its one-shot timer using the shared `refreshInterval`. Both popups show per-model rows with small Claude/OpenCode icons, flexible model names, content-sized numbers and the OpenCode provider ID as dim text when there is room. Only OpenCode rows with usage are added.

### Fixed

- **Startup without a neutral-message flash**: Claude and OpenCode have a pending state while their first result/cache/CLI check is pending; Claude keeps its previous loading look (icon, 0%/loading) and OpenCode draws nothing, and the neutral message appears only once every provider has settled to no usage.
- **Re-login required with no cached usage**: Claude stays visible with its icon and the Re-login required error only (no 0% meters in panel/popup), and the tooltip shows "Re-login required" instead of "Session 0% | Weekly 0%". With cached/previous usage data behaves as before.
- Tooltip never goes blank when a provider has usage but all its rows are hidden: falls back to the provider name (with the first budget for OpenCode budgets-only).
- Model checkboxes now match legacy `modelUsage` display names ("Fable 5") against the stored model-limit labels ("Fable") so checked models are shown in the popup.
- OpenCode deferred its state updates after a script result (`Qt.callLater`) so the #32 rule is kept for the process checker and token-stats timer; `poll-quick` still full-looks-up every 6th NOCLI back-off poll (about hourly); Refresh also refreshes Claude's token stats.
- **Panel rings for a provider that becomes visible later**: Qt 6.8's CurveRenderer could leave a `Shape` undrawn when it was first laid out while hidden at size 0 (the OpenCode rings, which only appear after the first poll; the earlier card popup rings showed the same symptom). `UsageRing.qml` now creates its Shape through a `Loader` active only while the ring is visible and has a size; Claude's always-visible rings render the same as before.

### Changed

- **Redesigned panel tooltip**: the hover tooltip is now a custom `toolTipItem` (`contents/ui/Tooltip.qml`) with a provider header (icon sized to the text, and "Claude Code"/"OpenCode" in theme text colour, bold, subText + 1 pt), one line per metric, the title styled like Plasma's default tooltip heading and all other lines like its subText (default font, normal weight, opacity 0.6), percentage colours matching each meter/bar (time-aware and severity aware; OpenCode meters and Today target use the same colours as the panel/popup), a separator above the OpenCode section when Claude is also shown, and reset counts written as "(1h 27m until quota reset)" (new string in all 15 languages); per-model limit reset notes are hidden when they match the weekly reset. The existing states and fallbacks (no-provider message, Loading..., re-login, error line, Claude fallback, Today/counted-from, service issues, OpenCode Go budget fallback) are kept.
- `install.sh` now restarts a running Plasma session itself (`kquitapp6 plasmashell`, waits up to 10 s for it to exit, then starts a detached `kstart plasmashell`) when `kquitapp6`/`kstart` are available, a Plasma session is running, a DBus session bus is set and Wayland or X11 display variables are present. `--no-restart` skips the restart; it prints the manual hint (and exits non-zero when a restart was attempted) if `kquitapp6` fails or Plasma does not exit, never starting a second instance. Install failures abort before any restart.
- **One global refresh interval and shared settings**: `refreshInterval` drives all providers' usage polling (Claude, OpenCode and future providers) and OpenCode's token-stats timer; the Refresh button refreshes all providers. Claude keeps its 3-minute floor/idle-rate, OpenCode uses the shared interval with back-off that may only slow retries. The OpenCode tab and the `opencodeEnabled`, `opencodeRefreshInterval`, `opencodePanelIcon`, `opencodeNotifications` and `opencodeProcessVisibility` entries were removed. The interval label says it applies to all providers.
- Removed the stale "By Model (Weekly)" (`models`) entry from the Popup tab card-order list; model limits are part of the Claude usage card in both popups.
- **Widget update checks follow this fork**: the update checker and the General settings tab read `https://raw.githubusercontent.com/hosua/plasma-ai-provider-usage/main/metadata.json` (parsed with `parseWidgetMetadataVersion()`, accepting only three numeric version components like `3.0.0`, with the same daily interval and hourly retry on a 404/invalid JSON) and open https://github.com/hosua/plasma-ai-provider-usage with `xdg-open`, instead of the original author's KDE Store product and `knewstuff-dialog6`/Discover. `metadata.json`'s Website, the General tab label and README install/update text now point at the fork, keeping credit to izll.
- **Renamed to "AI Usage"**: the user-visible widget name (metadata `Name`, panel/popup titles, tooltip heading, notification app name, README) is now "AI Usage" and the description mentions AI providers. The plugin Id, icon name, file names and config keys are unchanged so existing installs keep working.

## [3.0.0] - 2026-12-15

### Changed

- **Usage now comes from Claude Code itself, not from its sign-in token.** Anthropic does not allow third-party tools to use or intermediate Claude.ai credentials, and Claude Code's docs name usage tools that use the saved login as a cause of repeated logouts. The widget no longer reads `.credentials.json` or `.claude.json` and no longer calls the usage API with your OAuth token. A small script (`contents/scripts/usage_report.sh`) runs `claude auth status --json` for the sign-in, e-mail and plan, and `claude -p "/usage" --output-format stream-json` for the limits: a local command that sends no prompt, uses no turns and costs nothing, run with hooks, MCP servers, project settings and transcripts turned off, under `nice` and a 60-second timeout. Several widgets on one account share one run per refresh. If a run ever reports turns or cost, the widget stops running it and asks to be updated
- **Needs Claude Code installed and signed in** with a Claude subscription. New messages for "Claude Code is too old to report usage" (run `claude update`) and for a sign-in without a subscription (API key or cloud provider)
- The refresh interval is at least 3 minutes when the usage comes from Claude Code, since every refresh starts it for a few seconds. While no Claude Code process is running (in any visibility mode) it refreshes every 30 minutes at most, and at once when Claude Code starts
- The shared report lives in a private folder of your own (`$XDG_RUNTIME_DIR/claude-usage-widget`, else `/tmp/claude-usage-widget-<uid>`), keyed by a hash of the config folder and the account; a run that times out or is stopped leaves nothing behind
- "Re-login required" only appears when Claude Code's sign-in has run out or was refused; a report without limits keeps the last data and tries again
- Limits that are neither session, weekly nor scoped to a model show a readable name (e.g. "Team weekly")
- The Claude Code check uses the same lookup as the usage run (`PATH`, `~/.local/bin`, `~/.claude/local`, login shell)
- `install.sh` replaces the installed `contents/` instead of copying over it, so removed files don't stay behind
- While signed out, the widget checks `claude auth status` every minute instead of watching the credentials file
- When no 5-hour window is running (Claude Code then reports no session limit), Session shows 0% and "Not started", with no reset countdown and no session alert
- Extra usage without a monthly cap shows "Unlimited" instead of being hidden. The amount uses 0 decimals for zero-decimal currencies (JPY, KRW, ...)
- "Hide when Claude is not running" ignores the widget's own `claude` runs
- Account tab: "Credentials path" is now **Claude config folder** (an old value ending in `/.credentials.json` is read as its folder), "Custom API" is now **Custom usage endpoint (API key)** and works as before
- The proxy setting reaches Claude Code only as an http(s) proxy (`HTTPS_PROXY`); a SOCKS proxy still applies to the service status and update checks
- Rate limits on the usage back off 15, 30, then 60 minutes

### Removed

- Reading `.credentials.json` and `.claude.json`, and the direct `/api/oauth/usage` request with the OAuth token (`contents/scripts/fetch_usage.sh`)
- The **Automatically refresh expired session** setting and `contents/scripts/silent-refresh.sh`: Claude Code refreshes its own sign-in
- A credentials file outside a Claude config folder (for example one copied from another machine) can no longer be used
- The server's reason for disabled extra usage ([#58](https://github.com/izll/plasma-claude-usage/pull/58)) is not in Claude Code's report, so a disabled extra usage stays hidden (still shown with a custom usage endpoint)

## [2.9.0] - 2026-12-13

### Added

- **Even-pace line in the 7-day trend**: a dashed line goes from 0% at the start of each weekly window to 100% at its reset, so you can see if you use the weekly limit faster (trend above the line) or slower (below) than an even pace. Shown when "Time-proportional warnings" is on ([#53](https://github.com/izll/plasma-claude-usage/pull/53), thanks @gdevenyi)
- **Extra usage disabled reason**: when the server disables extra usage (for example `out_of_credits`), keeps the Extra Usage section visible and shows the reason instead of hiding it. Sections disabled by the user stay hidden ([#58](https://github.com/izll/plasma-claude-usage/pull/58), thanks @gdevenyi)
- **Active limit marker**: reads `is_active` from the usage API `limits` array and marks the currently binding limit (session, weekly, or model) with `●` after its title in both popups ([#60](https://github.com/izll/plasma-claude-usage/pull/60), thanks @gdevenyi)
- **Per-model reset countdown**: stores each model limit's own `resets_at` timestamp from the `limits` array and shows its reset countdown in both popups whenever it differs from the weekly reset time ([#61](https://github.com/izll/plasma-claude-usage/pull/61), thanks @gdevenyi)
- **Server limit severity in usage colours**: reads each entry's `severity` from the usage API `limits` array and lets a non-normal server severity raise the warning colour across all panel styles and both popups (local thresholds still apply) ([#59](https://github.com/izll/plasma-claude-usage/pull/59), thanks @gdevenyi)

### Fixed

- **Extra usage currency**: formats extra usage amounts using `extra_usage.currency` and `decimal_places` from the API instead of always showing `$` (USD) ([#57](https://github.com/izll/plasma-claude-usage/pull/57), thanks @gdevenyi)

## [2.8.0] - 2026-12-10

### Added

- **Segments panel style** (Panel tab → Style): each limit shows as a five-segment gauge with the number beside it (under it in a vertical panel), every segment standing for 20%. Lit segments take the usage colour, so the panel reads at a glance without rings or bars ([#46](https://github.com/izll/plasma-claude-usage/pull/46), thanks @EstebanBosse)
- **Daily target** (General tab → Display): the weekly limit shared evenly over the workdays of the weekly window (Mon–Fri, Sun–Thu or every day), summed up to the end of today (on the second of five workdays, 40%). A "Today" meter shows today's usage against today's allowance, the target minus the weekly usage at midnight: it starts at 0% every morning and reaches 100% when the weekly usage reaches today's target (66% used at midnight on the last workday and 70% now is 12%). When the widget did not see the usage at midnight (just installed, or the PC was off, and the usage grew in between, maybe on claude.ai or mobile), the day counts from the widget's first sample of today, and the popup says from when. On a day off with today's target already reached and nothing used today, the meter shows "—" instead of a red 100%. Every panel style adds it as one more meter, labelled "1d", the card popup as a third ring next to Session and Weekly, and the classic popup as a bar with what's left today, the target and the workdays left ([#47](https://github.com/izll/plasma-claude-usage/pull/47), [#51](https://github.com/izll/plasma-claude-usage/pull/51), thanks @EstebanBosse)

### Changed

- Classic popup: model limits (e.g. Fable) use the same full-width bar, bold name and coloured percentage as Session and Weekly, with the elapsed-time marker when time-proportional colours are on, instead of a small 60px bar ([#48](https://github.com/izll/plasma-claude-usage/pull/48), thanks @EstebanBosse)

### Fixed

- An outage of Claude Code and the Claude API no longer says the same thing three times in the popup: components with the same status share one line in the status card ("⚠ Claude API, Claude Code: Major outage"), and the header shows only the coloured dot while the card below spells the status out. Hovering the dot still lists the affected components ([#50](https://github.com/izll/plasma-claude-usage/pull/50), thanks @EstebanBosse)
- The footer no longer stays on "Loading..." when an error is known but no data has loaded yet: an expired or rejected sign-in (401/403), a rate limit or a network error at startup without cache. Both footers (card and classic) now check every error state, not only the error message ([#44](https://github.com/izll/plasma-claude-usage/issues/44), [#45](https://github.com/izll/plasma-claude-usage/pull/45), thanks @igorgbr)

## [2.7.1] - 2026-12-02

### Changed

- Settings: the Panel tab shows a note that its options apply only when the widget is in a panel, since a widget on the desktop shows the popup content instead. The controls stay enabled, so the settings can be prepared and still apply when the widget is moved back to a panel ([#37](https://github.com/izll/plasma-claude-usage/issues/37), [#43](https://github.com/izll/plasma-claude-usage/pull/43), thanks @igorgbr)

## [2.7.0] - 2026-12-01

### Added

- **Service status in the popup header**: a dot next to the title is green while Claude Code and the Claude API are operational, and orange or red with the status (e.g. "Partial outage") while they are not. Hover for the details, click to open status.claude.com

- **Show remaining instead of used** (General tab → Display): the panel, the popup and the tooltip show how much of each limit is left (e.g. 47% instead of 53%), with the elapsed-time marker flipped to match. Colours, alerts and the trend still follow the usage. Extra usage (a spend limit) is not flipped (requested in izll/plasma-codex-usage#1, thanks @26adriano)

- **A missing or expired Claude Code sign-in is shown as such.** When the credentials file holds no access token (never signed in, signed out, or the sign-in ended: Claude Code then leaves `"loginEnded": "time_limit"` next to an empty token), the popup says "Sign-in expired" or "Not logged in", explains that the desktop app's sign-in is separate, and has a **Sign in** button that runs `claude auth login` in a terminal. A notification is sent once when a working sign-in ends. While signed out the credentials file is checked every 30 seconds, so usage comes back by itself after signing in ([#41](https://github.com/izll/plasma-claude-usage/pull/41), thanks @OmenDjinn)

### Fixed

- The "Not logged in" hint compared the message text with its translation, and two code paths set the untranslated text, so other languages showed "Will retry automatically" instead.
- The tooltip no longer shows 0% for session and week while there is an error and no data.
- **Popup layout loop (100% CPU, popup stops responding, memory grows)**: the content was made narrower while the scroll bar was visible. With wrapping text (the "Values under 5 min" warning) the narrower content could fit again, which hid the bar, widened the content and made it overflow again, without end. The content width no longer follows the bar: in the card popup "Scrollable content" keeps the strip free (otherwise the bar lies over the edge in the rare case it shows), the classic popup always keeps it free ([#39](https://github.com/izll/plasma-claude-usage/pull/39), thanks @OmenDjinn)
- Settings: the combo boxes (process visibility, panel style, layout, ring centre, panel icon, popup style) wrote their setting on every index change, including while the page was being created ("Binding loop detected for property currentIndex" in the log). They now write only when the user picks an entry ([#40](https://github.com/izll/plasma-claude-usage/pull/40), thanks @OmenDjinn)
- **"Fully hide widget" on the desktop**: panels and the system tray honour it, the desktop did not, so a desktop widget stayed visible while Claude was not running. Its content and background are hidden there now ([#38](https://github.com/izll/plasma-claude-usage/pull/38), thanks @threechord82)
- A sign-in that ends while the widget waits out a rate limit now shows "Sign-in expired" and the Sign in button instead of the rate-limit state
- **Claude Code CLI not installed**: with only the desktop app installed, the widget showed "New login required", the footer stayed on "Loading..." forever, and "Open Claude" opened a terminal with `claude: command not found`. It now says "Claude Code not installed", explains that the widget needs it, and offers an "Install Claude Code" button (the setup guide) instead of the terminal buttons. It notices the installation within 5 minutes. The footer no longer says "Loading..." once an error is known ([#36](https://github.com/izll/plasma-claude-usage/issues/36), thanks @igorgbr)

## [2.6.1] - 2026-11-04

### Added

- **Proxy setting** (Account tab → Network): an HTTP, HTTPS or SOCKS5 proxy for the widget's own requests (usage, service status, update checks), e.g. `socks5h://127.0.0.1:1080`. Empty keeps connecting directly, and curl still honours `HTTPS_PROXY` / `ALL_PROXY`. Not used with a custom base URL ([#34](https://github.com/izll/plasma-claude-usage/issues/34), thanks @navrocky)

## [2.6.0] - 2026-11-04

### Added

- **Claude service status**: the widget reads status.claude.com at the refresh interval. While the `Claude Code` or `Claude API (api.anthropic.com)` component is degraded or down, a card above the usage data shows the component, its status and the incident title, and a click opens the status page. The panel icon gets a red dot and the tooltip lists the problem. Maintenance and the other components on the status page are ignored. Can be turned off with "Check status.claude.com" ([#33](https://github.com/izll/plasma-claude-usage/pull/33), thanks @noctuum)

## [2.5.4] - 2026-10-30

### Fixed

- **plasmashell crash after a token refresh while rate limited**: the token watcher cleared the rate limit state inside its own data handler, which disconnected its source while `plasma5support` was still delivering that data. `plasma5support` then wrote into the relay it had just deleted, and plasmashell later died with SIGSEGV in `QV4::ExecutableAllocator::allocate`. The reset now runs after the delivery ([#32](https://github.com/izll/plasma-claude-usage/pull/32), thanks @noctuum)

## [2.5.3] - 2026-10-25

### Changed

- The usage cache moved from the widget's settings to LocalStorage (SQLite): Plasma's layout file (`plasma-org.kde.plasma.desktop-appletsrc`) is no longer rewritten every 5 minutes, and instances showing the same account share one cache and trend history again. Without the LocalStorage module (a separate package on Debian and Ubuntu) the widget keeps using its settings ([#28](https://github.com/izll/plasma-claude-usage/pull/28), thanks @gdevenyi, who also tracked down the 2.5.2 memory leak independently)

### Fixed

- **Bogus "Breakdown" model row**: the usage API now returns `seven_day_breakdown`, a per-surface summary rather than a limit, and the popup showed it as "Breakdown 0%" in place of the real model limits (e.g. Fable from the `limits` array). Only `seven_day_*` entries with a numeric `utilization` count as model limits now

## [2.5.2] - 2026-10-22

### Fixed

- **plasmashell memory leak**: every cache save ran a new shell command named after the whole cached JSON, and Plasma keeps every such command name in memory, so plasmashell grew by megabytes per save (~5.6 MB/min with both usage widgets). The cache now lives in the widget's own settings and is saved without running a command; the old cache file is read once to carry the data over
- The process and token watchers poll one persistent source instead of starting a new command each time, and the Claude Code version recheck runs every 30 minutes and when the popup opens instead of every minute
- The "Show in panel" model checkboxes in the settings appear again (the page read the wrong field of the cached model list)

## [2.5.1] - 2026-10-19

### Added

- **Widget update notice**: the widget checks the KDE Store (the same data Discover uses) once a day for a newer version of itself. A green "Widget update X.Y.Z" badge in the popup footer opens "Get New Widgets"; the General settings tab shows the installed version with "Up to date" or an Update button. Can be turned off with "Check for widget updates"

## [2.5.0] - 2026-10-17

### Added

- **Ring logo size** setting (50–100%, default 85% of the ring's inner diameter) for the Logo and Logo + % ring modes

### Changed

- Settings are grouped into **General**, **Panel**, **Popup** and **Account** tabs instead of one long page; the tab names follow the widget's language
- Ring options are only enabled for the ring style, the ring logo size only in the logo modes
- The popup's update badge now says "Claude Code 2.1.x available", so it no longer looks like a widget update ([#27](https://github.com/izll/plasma-claude-usage/issues/27), thanks @rj-au)

## [2.4.2] - 2026-10-10

### Fixed

- plasmashell no longer hangs at 100% CPU with the "Bar" panel style in the vertical layout — the bars' height fed back into the widget's own height ([#26](https://github.com/izll/plasma-claude-usage/issues/26), thanks @grzebo)

## [2.4.1] - 2026-09-25

### Fixed

- 7-day trend now plots weekly usage instead of the 5-hour session, which reset every 5 hours and made the chart a sawtooth

## [2.4.0] - 2026-09-23

### Added

- **Metrics size** setting (100–300%) — scales the panel rings, bars, dots and text as well as the popup rings and bars; metrics are capped at the panel thickness so nothing gets clipped ([#23](https://github.com/izll/plasma-claude-usage/pull/23), thanks @noctuum)
- **Credentials path** setting — point the widget at another `.credentials.json`, or at the folder containing it, so several widget instances can show different accounts; empty keeps the previous behaviour ([#25](https://github.com/izll/plasma-claude-usage/pull/25), thanks @mpetruska)
- The configured folder also drives the account file, the token-stats scan and the `claude` process started by "Open Claude" and the silent session refresh; each configured instance keeps its own cache
- **Ring center** setting: percent, Claude logo, or logo with the percent on top
- **Window labels** option: small "5h" / "7d" in the corner of the panel rings
- **Panel margin** setting (default 4px, previously a fixed ~12px on each side)

### Fixed

- Popup keeps the right size after switching between card and classic style; the "resize after switching styles" hint is gone ([#24](https://github.com/izll/plasma-claude-usage/pull/24), thanks @noctuum)
- A manually resized (scrollable) popup no longer snaps back to full height when new content arrives
- Token Stats (Today) was always empty: the scan referenced a file that never existed, and the date filter never saw the timestamp
- A second account no longer shows the first account's e-mail and plan; usage, plan and trend are reset when the credentials path changes
- Panel icon selector stays available when the logo is shown inside the rings

## [2.3.6] - 2026-09-10

### Fixed

- Card popup no longer renders clipped on the right when the footer status line is long ("Updated 3m ago · Next update in 2m"); the status label now elides instead of forcing the card column past the popup edge

## [2.3.5] - 2026-08-30

### Fixed

- "Colors" section label translated in all 15 languages (was English-only outside EN/HU)
- "Token Stats (Today)" section title translated in all 15 languages (was untranslated everywhere)

## [2.3.4] - 2026-08-30

### Fixed

- "Show in panel" options are back in the main panel settings — the new Colors section had pushed them under the wrong heading; Colors (with background opacity) now follows them, matching the Codex widget layout

## [2.3.3] - 2026-08-30

### Added

- Time-proportional marker on the classic popup's session and weekly progress bars (shown when time-proportional warnings are enabled)

### Changed

- "Colors" is now its own section in settings, matching the Codex Usage widget layout

## [2.3.2] - 2026-08-30

### Added

- Icon size setting for the panel icon (Auto or 2–64 px) in General settings

### Changed

- Panel icon is rendered from SVG at the exact display size (device-pixel-ratio aware) — crisper icon, especially at larger sizes

## [2.3.1] - 2026-08-30

### Fixed

- "Rate limited" error when `.credentials.json` also contains an `mcpOAuth` section (OAuth MCP servers) — token parsing is now scoped to the `claudeAiOauth` object ([#21](https://github.com/izll/plasma-claude-usage/pull/21), thanks @OndraM)

## [2.3.0] - 2026-08-27

### Added

- Classic popup now includes all sections from card view: extra usage, token stats, 7-day trend, installations, quick links
- Section ordering and visibility settings now apply to both card and classic popup styles
- Style switch hint in settings — reminds users to resize the widget after changing styles

### Changed

- "Popup style" renamed to "Widget style" in settings (applies to desktop widgets too, not just panel popups)
- "Popup cards" section renamed to "Sections" and made visible in all styles

### Fixed

- Update check now uses curl subprocess — survives suspend/resume like the usage fetch
- Update indicator clears within 1 minute after upgrading (was only checked at startup)
- Toggling update check on/off immediately runs a version check and shows/hides the indicator
- Classic popup spacing — hidden sections (extra usage, tokens, etc.) no longer leave empty gaps
- Classic popup footer (Updated/Refresh) now always visible outside the scrollable area

## [2.2.1] - 2026-08-27

### Added

- Remaining time in panel tooltip — hovering now shows reset countdown (e.g. `3h 12m`) alongside usage percentages (#9)
- `$CLAUDE_CONFIG_DIR` environment variable support for users who moved their Claude config from `~/.claude/` (#19)

### Fixed

- Account email and plan tier now refresh on every credentials cycle, no longer goes stale after switching accounts (#20)

## [2.2.0] - 2026-08-26

### Added

- API fetch via curl subprocess instead of QML XMLHttpRequest — immune to plasmashell's stale network state after suspend/resume (thanks @lockshore, PR #17)
- Silent session refresh — opt-in setting to automatically refresh expired OAuth token in the background using a pty (thanks @bartekmp, PR #18)
- Credentials retry — retries credential reads up to 4 times on boot when file is empty or fails to parse
- Refresh button bypasses the 55s fetch throttle
- Red dot on panel icon for network errors
- Scrollable content now available for both card and classic popups

### Changed

- Network error (status 0) treated as transient — cached data stays visible with neutral notice instead of "Not logged in"
- "Run 'claude' to log in" only shown when actually logged out
- Footer scrolls with content instead of being fixed

### Removed

- Unused User-Agent header and version detection dependency

## [2.1.1] - 2026-08-10

### Added

- Scrollable content option for smaller desktop widgets (with scrollbar)

### Changed

- Desktop widget uses Plasma's native background at 100% opacity (thanks @Hody, PR #16)
- Custom background border and matching margins when opacity < 100%
- Opacity slider shows "Theme" label at 100%
- Card ordering moved to settings dialog

### Fixed

- Desktop card visibility fix

## [2.1.0] - 2026-07-15

### Added

- V2 UI redesign — card-based popup with configurable card order
- Ring panel style (default) with anti-aliased UsageRing component
- Time-proportional color warnings with configurable toggle (vs fixed thresholds)
- Bar style time-marker line showing elapsed period
- Desktop notifications for usage thresholds and quota resets
- Update checker with orange indicator dot on panel icon
- Process-dependent visibility (hide when Claude not running)
- Per-model dynamic breakdown from API limits array
- Extra usage (paid overage) tracking
- 7-day trend chart, token stats, IDE installations detection
- Account email and plan tier from credentials
- Quick links card with customizable buttons

### Changed

- Separated panel code into CompactView.qml
- Bar style text outline for readability

### Removed

- Circular style (replaced by Ring)

## [1.3.6] - 2026-06-20

### Added

- Vertical layout option for taller panels (thanks @nahall, issue #5)
- Panel metrics can now be stacked vertically to save horizontal space

## [1.3.5] - 2026-06-15

### Added

- Widget picker now shows proper preview image (progress ring + Claude logo + USAGE)
- About page shows correct icon via auto-install to system icon theme
- New `contents/screenshot.png` for KPackage widget picker preview

## [1.3.2] - 2026-06-10

### Fixed

- Widget icon not showing in panel widget picker dialog

## [1.3.1] - 2026-06-05

### Added

- Configurable background opacity for desktop mode (thanks @Endle)

### Changed

- Background opacity only applies on desktop, panel keeps default Plasma theme
- Default opacity set to 100% for consistent upgrade experience

## [1.3.0] - 2026-05-25

### Added

- Three panel display styles: Text (classic), Circular (ring charts), Bar (vertical bars)
- Claude icon can be hidden in panel
- Tooltip shows all enabled metrics

## [1.2.5] - 2026-05-20

### Added

- Configurable panel metrics: choose Session, Weekly, Sonnet independently
- Sonnet weekly usage can now be displayed in the panel (off by default)

## [1.2.1] - 2026-05-15

### Fixed

- Remove false decimal precision from percentage displays (thanks @robinpie)

## [1.2.0] - 2026-05-10

### Added

- Smart rate limit handling with `retry-after` header support
- Exponential backoff with automatic recovery
- Token watcher: instantly recovers when Claude Code refreshes the token
- Local data cache: shows last known values on restart (up to 24h)
- Stale detection: widget dims when data is outdated
- Rate limit warning in popup and settings for intervals under 5 min

### Changed

- Default refresh interval changed to 5 min to prevent rate limiting

## [1.1.0] - 2026-04-15

### Added

- Custom API base URL and API key support for proxy/gateway users
- 429 rate limit handling with auto-retry
- Token expired state with "Open Claude" button
- Dynamic Claude Code version detection for User-Agent
- All strings translated across 15 languages
- Install script

## [1.0.0] - 2025-12-01

### Added

- Initial release
- Session and weekly usage display
- Per-model breakdown (Sonnet/Opus)
- Configurable refresh interval
- Error handling for login issues

[3.0.0]: https://github.com/izll/plasma-claude-usage/compare/v2.9.0...v3.0.0
[2.9.0]: https://github.com/izll/plasma-claude-usage/compare/v2.8.0...v2.9.0
[2.8.0]: https://github.com/izll/plasma-claude-usage/compare/v2.7.1...v2.8.0
[2.7.1]: https://github.com/izll/plasma-claude-usage/compare/v2.7.0...v2.7.1
[2.7.0]: https://github.com/izll/plasma-claude-usage/compare/v2.6.1...v2.7.0
[2.6.1]: https://github.com/izll/plasma-claude-usage/compare/v2.6.0...v2.6.1
[2.6.0]: https://github.com/izll/plasma-claude-usage/compare/v2.5.4...v2.6.0
[2.5.4]: https://github.com/izll/plasma-claude-usage/compare/v2.5.3...v2.5.4
[2.5.3]: https://github.com/izll/plasma-claude-usage/compare/v2.5.2...v2.5.3
[2.5.2]: https://github.com/izll/plasma-claude-usage/compare/v2.5.1...v2.5.2
[2.5.1]: https://github.com/izll/plasma-claude-usage/compare/v2.5.0...v2.5.1
[2.5.0]: https://github.com/izll/plasma-claude-usage/compare/v2.4.2...v2.5.0
[2.4.2]: https://github.com/izll/plasma-claude-usage/compare/v2.4.1...v2.4.2
[2.4.1]: https://github.com/izll/plasma-claude-usage/compare/v2.4.0...v2.4.1
[2.4.0]: https://github.com/izll/plasma-claude-usage/compare/v2.3.5...v2.4.0
[2.3.6]: https://github.com/izll/plasma-claude-usage/pull/22
[2.3.5]: https://github.com/izll/plasma-claude-usage/compare/v2.3.4...v2.3.5
[2.3.4]: https://github.com/izll/plasma-claude-usage/compare/v2.3.3...v2.3.4
[2.3.3]: https://github.com/izll/plasma-claude-usage/compare/v2.3.2...v2.3.3
[2.3.2]: https://github.com/izll/plasma-claude-usage/compare/v2.3.1...v2.3.2
[2.3.1]: https://github.com/izll/plasma-claude-usage/compare/v2.3.0...v2.3.1
[2.3.0]: https://github.com/izll/plasma-claude-usage/compare/v2.2.1...v2.3.0
[2.2.1]: https://github.com/izll/plasma-claude-usage/compare/v2.2.0...v2.2.1
[2.2.0]: https://github.com/izll/plasma-claude-usage/compare/v2.1.1...v2.2.0
[2.1.1]: https://github.com/izll/plasma-claude-usage/compare/v2.1.0...v2.1.1
[2.1.0]: https://github.com/izll/plasma-claude-usage/compare/v1.3.6...v2.1.0
[1.3.6]: https://github.com/izll/plasma-claude-usage/compare/v1.3.5...v1.3.6
[1.3.5]: https://github.com/izll/plasma-claude-usage/compare/v1.3.2...v1.3.5
[1.3.2]: https://github.com/izll/plasma-claude-usage/compare/v1.3.1...v1.3.2
[1.3.1]: https://github.com/izll/plasma-claude-usage/compare/v1.3.0...v1.3.1
[1.3.0]: https://github.com/izll/plasma-claude-usage/compare/v1.2.5...v1.3.0
[1.2.5]: https://github.com/izll/plasma-claude-usage/compare/v1.2.1...v1.2.5
[1.2.1]: https://github.com/izll/plasma-claude-usage/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/izll/plasma-claude-usage/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/izll/plasma-claude-usage/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/izll/plasma-claude-usage/releases/tag/v1.0.0
