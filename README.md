# AI Usage Widget

A KDE Plasma 6 widget that displays your AI provider usage statistics (Claude Code and OpenCode Go) in the taskbar.

![Popup](screenshots/popup.png)

## Features

- **4 Panel Styles**: Ring (anti-aliased progress rings), Text (percentage + dot), Bar (vertical bars with time marker), Segments (five gradually filling bars + number)
  ![Panel](screenshots/panel.png)
- **Panel Customization**: Size and Spacing (Small, Medium, Large), metrics size (100–300%), ring center (percent, Claude logo, or logo + percent) with adjustable logo size, 5h/7d window labels, panel margin and icon size
- **Show Remaining**: Optionally show how much of each limit is left instead of how much is used
- **Daily Target**: Optional "Today" meter for spreading the weekly limit over your workdays (Mon–Fri, Sun–Thu or every day): it starts at 0% each day and reaches 100% when weekly usage reaches an even share of the weekly limit up to the end of today (e.g. 40% on the second of five workdays)
- **Time-Proportional Coloring**: Colors based on elapsed time vs usage ratio (configurable, can switch to fixed 50/80/100% thresholds), plus a dashed even-pace line in the 7-day trend
- **Card Popup**: Modern card-based popup with configurable card order and visibility (via settings)
  - Account info, a compact Claude Code card (Session, Weekly, per-model limits with the active limit marked ● and its own reset countdown, and Today's target when enabled), an OpenCode account and Go card (workspace, plan, rolling/weekly/monthly rows and budgets), extra usage (in your account's currency, "Unlimited" without a monthly cap), today's per-model token stats (Claude Code and OpenCode models with provider icons), trend chart (Claude and OpenCode weekly usage), CLI versions and installations, quick links
- **Classic Popup**: Traditional layout with progress bars (switchable in settings)
- **Desktop Notifications**: Alerts when usage crosses thresholds (50/80/95% session, 95% weekly, quota reset)
- **Update Checker**: Orange dot on panel icon when a new Claude Code version is available
- **Claude Service Status**: A status dot in the popup header (green when operational), plus a card in the popup and a red dot on the panel icon while Claude Code or the Claude API is degraded or down on [status.claude.com](https://status.claude.com) (can be turned off)
- **Widget Update Notice**: Green badge in the popup when a newer version is on this fork's [GitHub repository](https://github.com/hosua/plasma-ai-provider-usage), opening its page
- **Process Visibility**: Per-provider visibility when its process is not running (`always`, hide usage and keep the icon, or fully hide)
- **Configurable Refresh**: One shared interval (default 5 min) drives Claude Code, OpenCode and their token stats; **Refresh** refreshes all providers
- **No usage, no clutter**: A provider that is not installed, signed out, has no subscription/plan or has no data shows nothing at all (no icon, percentages or error text). If no provider has usage, the panel shows the widget's generic icon and the popup shows a short neutral message
- **Smart Rate Limit Handling**: Backs off (15/30/60 min) when the usage is rate limited, keeping the last data on screen
- **Local Cache**: Remembers last data on restart (up to 24h)
- **Stale Detection**: Widget dims when data is outdated
- **Error Handling**: Clear messages when not logged in, the sign-in expired (with a Sign in button), Claude Code is not installed or too old, a re-login is needed, or rate limited
- **No Token Access**: Usage and account details come from Claude Code itself (`claude -p "/usage"`, `claude auth status`); the widget never reads your sign-in files (see [Privacy & compliance](#privacy--compliance))
- **Custom Usage Endpoint**: Optional proxy/gateway with custom base URL and API key
- **Proxy Support**: Optional HTTP or HTTPS proxy for the usage (SOCKS5 for the widget's other requests) (Account tab)
- **Multiple Accounts**: Point a widget at another Claude config folder
- **OpenCode Go (optional second provider)**: Shows OpenCode Go rolling (5h), weekly and monthly limits (plus budgets and a Usage page link) next to Claude's meters, each provider with its own icon. Needs the OpenCode CLI signed in to OpenCode Console with an OpenCode Go plan; it shares the global refresh interval, panel icon, notifications and process-visibility settings, and is hidden completely when it has no usage
- **Configurable Background Opacity**: Adjustable transparency for desktop placement
- **15 Languages**: EN, HU, DE, FR, ES, IT, PT, RU, PL, NL, TR, JA, KO, ZH-CN, ZH-TW
- **No Dependencies**: Pure QML and a small shell script, no Python required

## Requirements

- KDE Plasma 6.0 or later
- Claude Code CLI installed and signed in with a Claude subscription (Pro, Max, Team or Enterprise), a version whose `claude -p "/usage"` reports `usage_report` (tested with 2.1.339)
- Optional: OpenCode CLI installed and signed in to OpenCode Console with an OpenCode Go plan (for the OpenCode Go meters)
- `flock`, `timeout`, `nice` and `sha256sum` (util-linux and coreutils, present on every Linux desktop)

## Installation

### From Source (this fork)

```bash
git clone https://github.com/hosua/plasma-ai-provider-usage.git
cd plasma-ai-provider-usage
./install.sh
```

`install.sh` installs the widget and restarts a running Plasma session (`--no-restart` skips the restart). The original project by izll is at [izll/plasma-claude-usage](https://github.com/izll/plasma-claude-usage); the KDE Store entry belongs to the original author and does not receive this fork's updates.

### Manual Installation

```bash
kpackagetool6 -t Plasma/Applet -i claude-usage-widget.plasmoid
```

## Usage

1. Make sure you're signed in to Claude Code (`claude auth status` in a terminal; `claude auth login` to sign in)
2. Add the widget to your panel
3. Click the widget to see detailed usage statistics
4. While signed in through claude.ai (no custom base URL), the popup footer's icon-only **Reload session** button (with a tooltip) checks auth status first, then opens `claude auth login` in a terminal to refresh the plan and session. It does not log you out first, so closing the terminal early cancels safely. The widget then watches `claude auth status` for up to 5 minutes and reloads the plan and usage whenever the sign-in changes, including automatic token refreshes. The button is briefly disabled after launching to avoid opening two terminals from a double click.

## Configuration

Right-click the widget and select **Configure...** to open the settings. They are grouped into tabs:

- **General**: language, global refresh interval, notifications, update checks, service status, colors, visibility when a provider is not running
- **Panel**: style, size and spacing, per-meter checkboxes grouped by provider (**Claude**: Session, Weekly and the model-limit checkboxes, ticked by default; **OpenCode**: Rolling (5h), Weekly, Monthly), layout, primary-provider-only mode (show only Claude or only OpenCode in the panel and reveal the other provider on hover or while the popup is open; falls back to a provider with usage if the primary has none or is process-hidden), metrics size, margin, ring center and logo size, window labels, shared panel icon
- **Popup**: card or classic style, scrolling, desktop background opacity, card order, quick links
- **Account**: Claude config folder, custom usage endpoint, proxy

The refresh interval applies to every provider: Claude Code, OpenCode and their token stats all use the same setting (no per-provider interval). **Refresh** refreshes every provider. The interval is at least 3 minutes when the usage comes from Claude Code: every refresh starts Claude Code for a few seconds. While no Claude Code process is running, only your other devices can change the usage, so Claude's polling then runs every 30 minutes at most; it fetches at once when Claude Code starts. OpenCode uses the shared interval directly, with its own back-off only ever making retries slower when it has no CLI or is signed out/no plan.

A provider whose usage is still loading or pending counts as shown so startup keeps the previous loading appearance; the neutral message only appears once every provider has settled. A provider with no usage (not installed, signed out, no subscription/plan or no data) shows nothing at all: no icon, no percentages and no error text in the panel, and no card/section/tooltip line in the popup. This applies to Claude too. If no provider has usage, the panel shows the widget's generic icon and the popup shows "No provider with usage found. Sign in to Claude Code or OpenCode." Real errors for a provider that has usage (cached data with a network error, rate limit, unsafe/too-old Claude Code, or Claude's re-login-required state, which means the account did have a subscription) are still shown.

### Claude Config Folder (optional)

By default the widget uses Claude Code's own account: `$CLAUDE_CONFIG_DIR` when it is set, else `~/.claude` — no configuration needed.

Because plasmashell does not inherit your shell environment, `$CLAUDE_CONFIG_DIR` is only visible to the widget if it was exported before your session started. If it wasn't, or if you use a second account, set the folder explicitly:

| Setting | Description |
|---|---|
| **Claude config folder** | The folder Claude Code keeps that account in, e.g. `~/work-claude` |

A leading `~` is expanded; `$VARIABLES` inside the value are not. A value from an older version that ends in `/.credentials.json` is read as its folder; the widget does not open that file.

The folder is passed as `CLAUDE_CONFIG_DIR` to every `claude` process the widget starts (the usage run, `claude auth status`, the **Open Claude** and **Sign in** buttons) and used for the `projects/` scan behind today's token stats, so pointing the widget at a second account moves the whole popup to that account.

Leave the field empty to go back to the default behaviour.

### Custom Usage Endpoint (optional)

If you use a custom API proxy or gateway, the widget can skip Claude Code entirely and call your endpoint with an API key instead.

| Setting | Description |
|---|---|
| **Base URL** | Your proxy URL, e.g. `https://your-proxy.example.com` |
| **API key** | Your `ANTHROPIC_API_KEY` |

> **Note:** The widget calls `/api/oauth/usage`, not the standard `/v1/messages` endpoint. Use the root URL without any path suffix — e.g. `https://api.anthropic.com`, not `https://api.anthropic.com/v1`.

When a base URL is configured, the widget authenticates with `x-api-key`. Leave the Base URL field empty to get the usage from Claude Code again.

### Proxy (optional)

Claude Code takes an HTTP or HTTPS proxy, so an `http://` or `https://` value is passed to it as `HTTPS_PROXY`. A SOCKS proxy (`socks5h://...`) only applies to the widget's own `curl` requests (service status, update checks); for the usage, export `HTTPS_PROXY` in your session instead.

### Primary-provider-only panel (optional)

On the **Panel** tab, turn on **Show only the primary provider (others on hover)** and choose the **Primary provider** (Claude or OpenCode). While enabled and both providers are shown, only the primary provider's panel group is displayed; the other provider's icon and meters (including Claude's model and Today meters when Claude is not primary) appear while the pointer is over the widget, and stay visible while the popup is expanded. A 300 ms leave delay keeps the panel from flickering when its width changes. If the selected primary provider is not shown (no usage or process-hidden), the other shown provider stays visible so the panel is not empty; if no provider has usage, the panel shows the generic widget icon. The tooltip and popup still show all shown providers.

## How It Works

The widget asks Claude Code for the usage, the same numbers `/usage` shows in a Claude Code session:

1. `contents/scripts/usage_report.sh` finds `claude` (on `PATH`, in `~/.local/bin`, or through a login shell) and runs `claude auth status --json` for the sign-in, the e-mail and the plan. Signed out, it stops here.
2. Signed in, it runs `claude -p "/usage" --output-format stream-json` and passes on the `usage_report` Claude Code prints. `/usage` is a local command: it sends no prompt, uses no turns and costs nothing. The run has hooks, MCP servers, project settings and session transcripts turned off (`--settings '{"disableAllHooks":true}' --setting-sources user --strict-mcp-config --safe-mode --no-session-persistence`), runs from `$XDG_RUNTIME_DIR` under `nice` with a 60-second timeout, and takes about 6 seconds and 180 MB for that time.
3. The report is kept for 60 seconds in `$XDG_RUNTIME_DIR/claude-usage-widget/` (a folder of your own, mode 700; without `XDG_RUNTIME_DIR`, `/tmp/claude-usage-widget-<uid>`), named after a hash of the config folder and the account, so several widgets on one account share one run per refresh and another account never sees it. A run that times out or is stopped leaves no report behind.
4. `contents/ui/usageparse.js` turns the report into the session, weekly and per-model limits, their reset times, severity and the limit that applies now, and the extra usage.

If a run ever reports turns or cost, the script stops every further run and the widget says "Claude Code's /usage output changed. Update the widget." until the Refresh button finds a clean run again.

### Data Source

`claude -p "/usage"` prints one JSON line per event. The widget uses the assistant line's top-level `usage_report`:

```json
{
  "rate_limits": {
    "limits": [
      {"kind": "session",       "percent": 14, "resets_at": "...", "severity": "normal",  "is_active": false, "scope": null},
      {"kind": "weekly_all",    "percent": 79, "resets_at": "...", "severity": "warning", "is_active": true,  "scope": null},
      {"kind": "weekly_scoped", "percent": 6,  "resets_at": "...", "severity": "normal",  "is_active": false,
       "scope": {"model": {"display_name": "Fable"}, "surface": null}}
    ],
    "extra_usage": {"is_enabled": false, "monthly_limit": null, "used_credits": null, "utilization": null, "currency": null}
  }
}
```

Rows are classified on `kind`. Without a `session` row the 5-hour window has not started: the widget shows 0% and "Not started". Claude Code marks `usage_report` as experimental, so its shape may change; the widget then keeps the last data and says so.

The custom usage endpoint still uses the older shape (`GET <base URL>/api/oauth/usage` with `x-api-key` and `anthropic-beta: oauth-2025-04-20`).

### OpenCode Go (optional)

The widget can show OpenCode Go usage next to Claude's numbers, with its own OpenCode icon (and its own ring logo in the logo ring modes). There is no separate OpenCode settings tab or enable switch: OpenCode is shown only when it actually has usage (its CLI is found, signed in and returns limits), and uses the shared refresh interval, shared panel icon (Claude → `opencode.svg`, Tile → `opencode-tile.svg`), notifications and process-visibility settings. Old saved `opencode*` settings are ignored.

It needs the [OpenCode](https://opencode.ai) CLI installed and signed in to OpenCode Console with an **OpenCode Go** plan. `contents/scripts/opencode_usage.sh` runs the same `opencode` your shell does (`$SHELL -ic 'command -v opencode'`, falling back to `PATH`, `~/.opencode/bin` and `~/.local/bin`) and asks the CLI itself: `opencode api experimental.usage.limits` for the usage limits and `opencode stats --json --days 0 --models` for today's per-model tokens (both under `timeout 30`, from the runtime folder, never reading OpenCode's auth or credential files). The usage response gives the workspace name and usage page URL, the rolling (5-hour), weekly and monthly Go limits, and any USD budgets.

What it shows:

- **Panel**: a separator gap, the OpenCode icon (follows "Show icon", "Icon size" and the shared panel icon setting), then rolling, weekly and monthly meters in the same style as Claude's (ring, text, bar or segments; vertical layouts included). Their show checkboxes are in the OpenCode group on the Panel tab and also control the tooltip and popup rows.
- **Popup**: an account block (workspace and plan; the CLI reports no e-mail), then an OpenCode Go card (card style) or section (classic style) with the icon, Rolling (5h)/Weekly/Monthly rows and reset countdowns, a **Limited** note when a limit is limited, USD budget rows when present, and a **Usage page** button in its header that opens the workspace's usage page. The 7-day trend adds an OpenCode weekly usage line, and the versions card shows the OpenCode CLI version. The card style uses the same compact `ModelRow` as the Claude Code card.
- **Tooltip**: its own section below a horizontal separator (when Claude is also shown): the OpenCode icon and "OpenCode" header (theme text colour, bold, one point above the tooltip's default text), then 5h, Weekly and Monthly each on its own line as `label: X%` with the bar-matching percentage colour and reset countdown like `(1h 27m until quota reset)`. The heading is always "AI Usage".

OpenCode shares the General tab's refresh interval and notifications: notifications use the same thresholds as Claude's (`[50,80,95]` for rolling and budgets, `[95]` for weekly/monthly), fire only while OpenCode usage is shown, and are controlled by the shared "Notifications" checkbox. Rolling (5h), Weekly and Monthly visibility are controlled by the OpenCode group of checkboxes on the **Panel** tab, which affect the panel, tooltip and popup rows.

Process visibility (`always`, `hide_usage`, `fully_hidden`) is also shared and applied per provider: Claude checks Claude processes as before, OpenCode checks its own process/desktop app with its own `opencodeProcessChecker`. In `hide_usage` a provider with usage keeps its icon in the panel and hides only its meters while its process is not running; in `fully_hidden` its group is hidden then, and the whole widget is hidden while a provider has usage but none is shown. OpenCode's process check counts an interactive `opencode` process or the desktop app (`ai.opencode`), not the permanent background service (`opencode serve --service`), `opencode api`, or acp/service helpers.

Back-off: the first OpenCode check does the full lookup. If the CLI is missing (`NOCLI`), the widget re-checks every 10 minutes (or the shared refresh interval if slower) with a quick lookup that skips the shell (`opencode_usage.sh poll-quick`; every 6th back-off poll does a full lookup) and stops running the OpenCode process checker; **Refresh** or changing the refresh interval asks for a full check again. After `signedout` or `nogo`, it re-checks every 5 minutes (or the shared interval if slower). OpenCode is hidden until its CLI is found and it has usage.

The OpenCode process check also ignores results while a poll is in flight and for 10 s after.

Today's token stats also include OpenCode's models from `opencode stats --json --days 0 --models`, refreshed on the same global `refreshInterval` while OpenCode has usage. Variants of the same provider/model are merged and the total is input + output + reasoning (cache reads/writes excluded, matching the Claude Code scan). OpenCode rows are only shown while OpenCode has usage and carry a small OpenCode icon and the provider ID (`opencode-go`, `opencode`, `claude-agent`, ...) when there is room; Claude Code rows carry the Claude icon. Claude Code's `<synthetic>` pseudo-model is dropped, and `~/.claude/projects` rows written by OpenCode's claude-agent provider (`opencode-go/...`, `opencode/...`, `claude-agent/...`, variant names with `#`) are skipped there so they are not counted twice.

The widget never reads OpenCode's auth or credential files and never calls OpenCode's HTTP API with a token: only the CLI's own documented `api` and `stats` commands are used.

## Privacy & Compliance

Anthropic's [legal and compliance page](https://code.claude.com/docs/en/legal-and-compliance) does not allow third-party tools to route requests through Claude.ai plan credentials or to collect, store or intermediate Claude.ai credentials and session tokens, and Claude Code's troubleshooting docs list "a program other than Claude Code that can use your saved login, such as a tool that shows your usage" as a cause of repeated logouts. Earlier versions read `.credentials.json` and called the usage API with your OAuth token. This version doesn't:

- It never reads `.credentials.json` or `.claude.json`, and never handles a token. Usage and account details come from unmodified Claude Code, run on your machine under your own sign-in, through its documented `-p` mode and `auth status` command.
- `/usage` sends no prompt and costs nothing; the widget checks that on every run (no turns, zero cost) and stops if that ever changes.
- Nothing is written to your Claude Code history: no transcript (`--no-session-persistence`), no hooks, no MCP servers.
- The kept report (limits and percentages, no tokens) lives in `$XDG_RUNTIME_DIR`, readable only by you, and is gone after a reboot. The widget's own cache holds the same numbers, your plan name and the trend samples.
- Nothing is sent anywhere except by Claude Code itself to Anthropic, and the optional status, Claude Code version and widget update checks (this fork's GitHub `metadata.json`).

The widget does run `/usage` on a timer (every 5 minutes by default, 3 at least, 30 while Claude Code is not running). That is automated use of Claude Code; if in doubt, raise the interval.

## Troubleshooting

### "Not logged in" or "Sign-in expired" error

Claude Code is not signed in for the folder the widget uses. Check and sign in:
```bash
claude auth status
claude auth login
```
The popup's **Sign in** button runs `claude auth login` in a terminal. While signed out the widget checks `claude auth status` every minute, so the usage comes back by itself. With a **Claude config folder** set, sign in with `CLAUDE_CONFIG_DIR=<that folder> claude auth login`.

### "Claude Code not installed" error

The widget runs Claude Code to get the usage. [Install it](https://code.claude.com/docs/en/setup); `claude` must be on `PATH`, in `~/.local/bin` or `~/.claude/local`, or found by `bash -lc 'command -v claude'` (looked for in that order).

### "Re-login required" error

Claude Code's sign-in has run out or was refused (`claude auth status` shows an expiry in the past, or the run failed with an authentication error). Open Claude Code and run `/login`; the popup's **Open Claude** button opens it.

### Plan or session shows an old plan

`claude auth status --json` can report a stale plan tier until Claude Code signs in again. While signed in through claude.ai, click the **Reload session** button (person icon, with tooltip) in the popup footer: it checks auth status, runs `claude auth login` without logging out first, then re-reads the plan and usage whenever the sign-in changes during the 5-minute watch.

### "Claude Code is too old to report usage" error

Your Claude Code prints no `usage_report`, has no `auth status`, or rejects one of the flags the widget uses. Update it with `claude update` (or the popup's **Update** button).

### "Usage needs a Claude subscription sign-in" error

Claude Code is signed in with an API key or a cloud provider, which have no subscription limits. Sign in with your Claude account: `claude auth login`.

### "Claude Code's /usage output changed" error

A `/usage` run reported turns or cost, so the widget stopped running it. Update the widget. The **Refresh** button tries once more and resumes polling if the run is clean.

### "Network error - showing cached data"

Claude Code could not fetch the usage this time (offline, a timeout, or a report without limits), or the widget's state folder is not private (logged as `ERROR`). The widget keeps the last data, dims it when it gets old, and tries again at the next refresh.

### "Rate limited" error

Claude Code reported the usage fetch as rate limited ("rate limited until", "last-known usage"). The widget keeps the last data and tries again after 15, 30, then 60 minutes; with a custom endpoint it follows `retry-after` (else 5/10/15 min).

### "Invalid API key" error

The API key in the widget settings is wrong or revoked. Open **Configure...** and update it.

### "Endpoint not found — check base URL" error

The base URL in the widget settings doesn't point to a valid API. Make sure you're using the root URL without `/v1`, e.g. `https://api.anthropic.com`.

### Widget shows 0%

- A session at 0% with "Not started" is normal: no 5-hour window is running
- Click the refresh button in the popup
- Check logs: `journalctl --user -f | grep -i claude`
- Run the script by hand: `sh ~/.local/share/plasma/plasmoids/org.kde.plasma.claudeusage/contents/scripts/usage_report.sh force` (it prints your e-mail on the `AUTH` line)

## File Structure

```
claude-usage-widget/
├── metadata.json              # Widget metadata
├── install.sh                 # Installs the widget and restarts Plasma (--no-restart skips the restart)
├── contents/
│   ├── config/
│   │   ├── config.qml         # Settings tabs
│   │   └── main.xml           # Configuration schema
│   ├── scripts/
│   │   ├── usage_report.sh    # Runs claude auth status and claude -p "/usage"
│   │   └── opencode_usage.sh  # Runs opencode api ... / opencode stats (poll, poll-quick, stats, which)
│   ├── ui/
│   │   ├── main.qml           # Core logic, data, runner wiring
│   │   ├── OpenCodeProvider.qml # OpenCode Go poller/parser and alerts
│   │   ├── usageparse.js      # Parses the usage report and the runner output
│   │   ├── CompactView.qml    # Panel representation (text/bar/ring/segments)
│   │   ├── FullView.qml       # Card popup with drag & drop
│   │   ├── Tooltip.qml        # Panel hover tooltip (provider sections, one metric per line)
│   │   ├── UsageRing.qml      # Anti-aliased progress ring component
│   │   ├── SegmentMeter.qml   # Five-segment gauge (segments panel style)
│   │   ├── CacheStore.qml     # Usage cache in LocalStorage (SQLite)
│   │   ├── ServiceStatusCard.qml # status.claude.com problem card
│   │   ├── ServiceStatusDot.qml  # status dot in the popup header
│   │   ├── ModelRow.qml       # Model breakdown row component
│   │   ├── TrendChart.qml     # 7-day trend chart component
│   │   ├── configGeneral.qml  # Settings: General tab
│   │   ├── configPanel.qml    # Settings: Panel tab
│   │   ├── configPopup.qml    # Settings: Popup tab
│   │   ├── configAccount.qml  # Settings: Account tab
│   │   └── Translations.qml   # i18n (15 languages)
│   └── icons/
│       ├── claude-usage-widget.svg # Widget icon (AI sparkle in a gauge)
│       ├── claude.svg         # Claude logo (orange)
│       ├── claude-tile.svg    # Claude tile icon
│       ├── opencode.svg       # OpenCode logo
│       └── opencode-tile.svg  # OpenCode tile icon
├── tests/
│   ├── parse_test.qml         # usageparse.js tests (offscreen qml)
│   ├── fixtures.js            # Sanitised report shapes for parse_test.qml
│   ├── runner_test.sh         # usage_report.sh tests
│   ├── fake-claude.sh         # claude stand-in for runner_test.sh
│   ├── opencode_runner_test.sh # opencode_usage.sh tests
│   └── fake-opencode.sh       # opencode stand-in for opencode_runner_test.sh
└── screenshots/               # Preview images
```

## License

GPL-3.0-or-later

## Author

Original project by izll ([izll/plasma-claude-usage](https://github.com/izll/plasma-claude-usage)). This fork is maintained at [hosua/plasma-ai-provider-usage](https://github.com/hosua/plasma-ai-provider-usage).

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for a detailed version history.
