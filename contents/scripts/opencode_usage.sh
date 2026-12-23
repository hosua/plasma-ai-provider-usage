#!/bin/sh
# Asks OpenCode's local server for OpenCode Go usage:
# `opencode api experimental.usage.limits` prints the usage limits as JSON.
# The widget never reads OpenCode's auth or credential files and never calls
# OpenCode's HTTP API with a token: only the CLI's own `api` command is used.
#
# Usage: opencode_usage.sh [poll|poll-quick|stats|which]
#   poll        (default) look up the CLI, call the usage operation and print
#               the line protocol below
#   poll-quick  same as poll, but skips the shell lookup (a cheap
#               re-check after NOCLI)
#   stats       run `opencode stats --json --days 0 --models` for today's
#               per-model tokens and print STATS <json> on one line
#   which       only print CLI <path> or NOCLI (the widget's CLI check)
#
# Output, one item per line (parsed by contents/ui/usageparse.js):
#   NOCLI                       OpenCode not found; nothing else follows
#   CLI <path>                  where OpenCode was found
#   VERSION <x.y.z>             the CLI's version (poll modes, when it has one)
#   LIMITS <json>               the whole response on one line
#   SIGNEDOUT                   the response has data: null (not signed in)
#   STATS <json>                opencode stats output on one line (stats mode)
#   ERROR <reason>              the call failed, timed out or gave no JSON
#   STATUS <exit code>          exit status of the opencode call
#
# The background service: `opencode api` talks to OpenCode's background
# server. When it is not running the CLI may try to start or reach it and
# hang until the timeout, so the call is always made under `timeout 30`: a
# missing service shows up as ERROR timeout / STATUS 124, which the widget
# treats as "no data this time" and retries on the next poll. We do not run
# `opencode service start` ourselves (that would spawn a daemon from a panel
# widget) and we do not run `service status` first (an extra CLI start-up
# per poll for no gain).
#
# Every opencode process runs from the runtime folder with stdin from
# /dev/null, under nice -n 10 and a timeout. The command text is constant.
#
# Test hooks: OPENCODE_USAGE_CLI (path of opencode),
# OPENCODE_USAGE_TIMEOUT (seconds, default 30), OPENCODE_USAGE_HOME_LOOKUP=0
# (skip ~/.opencode/bin and ~/.local/bin), OPENCODE_USAGE_SHELL_LOOKUP=0 (skip
# the interactive shell lookup).

MODE=${1:-poll}
TIMEOUT=${OPENCODE_USAGE_TIMEOUT:-30}
umask 077

if [ -n "$XDG_RUNTIME_DIR" ] && [ -d "$XDG_RUNTIME_DIR" ]; then
    RUNTIME=$XDG_RUNTIME_DIR
    STATE="$RUNTIME/opencode-usage-widget"
else
    RUNTIME=/tmp
    STATE="/tmp/opencode-usage-widget-$(id -u)"
fi

# The same folder for every opencode process: no project files apply there.
safe() {
    ( cd "$RUNTIME" || exit 1
      exec "$@" )
}

# --- OpenCode ---------------------------------------------------------------
# plasmashell's PATH differs from the terminal's (it lacks nvm and the like,
# and may hold another program called opencode), so the user's interactive
# shell decides: whatever it would run for `opencode` wins. plasmashell's PATH
# and the usual folders are only fallbacks. The widget's CLI check uses this
# same lookup (which mode).
shell_opencode() {
    sh=${SHELL:-bash}
    case "${sh##*/}" in bash | zsh | fish) ;; *) sh=bash ;; esac
    # Shell startup files may print other things too: keep the last executable
    safe timeout -k 2 10 "$sh" -ic 'command -v opencode' 2>/dev/null </dev/null | {
        found=
        while IFS= read -r c; do
            case "$c" in /*) [ -x "$c" ] && found=$c ;; esac
        done
        [ -n "$found" ] && printf '%s\n' "$found"
    }
}

find_opencode() {
    if [ -n "$OPENCODE_USAGE_CLI" ]; then
        [ -x "$OPENCODE_USAGE_CLI" ] && printf '%s\n' "$OPENCODE_USAGE_CLI"
        return
    fi
    # Cheap background re-checks skip the shell (it may take seconds).
    if [ "$MODE" != "poll-quick" ] && [ "$OPENCODE_USAGE_SHELL_LOOKUP" != "0" ]; then
        c=$(shell_opencode)
        if [ -n "$c" ]; then printf '%s\n' "$c"; return; fi
    fi
    c=$(command -v opencode 2>/dev/null)
    case "$c" in /*) [ -x "$c" ] && { printf '%s\n' "$c"; return; } ;; esac
    [ "$OPENCODE_USAGE_HOME_LOOKUP" = "0" ] && return
    for c in "$HOME/.opencode/bin/opencode" "$HOME/.local/bin/opencode"; do
        if [ -x "$c" ]; then printf '%s\n' "$c"; return; fi
    done
}

CLI=$(find_opencode)
if [ -z "$CLI" ]; then
    echo "NOCLI"
    exit 0
fi
if [ "$MODE" = "which" ]; then
    echo "CLI $CLI"
    exit 0
fi

# Only a folder of our own, not a link, mode 700: /tmp is shared, and a
# folder someone else made there could hold links or other files.
mkdir -m 700 "$STATE" 2>/dev/null
if [ -L "$STATE" ] || [ ! -d "$STATE" ] || [ ! -O "$STATE" ]; then
    echo "ERROR state folder $STATE is not a private folder of this user"
    echo "STATUS 1"
    exit 0
fi
chmod 700 "$STATE" 2>/dev/null
if [ "$(stat -c %a "$STATE" 2>/dev/null)" != "700" ]; then
    echo "ERROR state folder $STATE is not mode 700"
    echo "STATUS 1"
    exit 0
fi

ERR=$(mktemp "$STATE/err.XXXXXX") || exit 1
trap 'rm -f "$ERR"' EXIT
trap 'exit 143' HUP INT TERM

# One printable line, short: never leak a token-looking blob or control chars
redact_line() {
    sed 's/sk-[A-Za-z0-9_-]*/sk-***/g'
}
sanitize_line() {
    tr '\r\n\t' '   ' | tr -cd '[:print:]' | redact_line
}
one_line() {
    head -c 300 "$1" 2>/dev/null | sanitize_line
}

if [ "$MODE" = "stats" ]; then
    RAW=$(safe nice -n 10 timeout -k 5 "$TIMEOUT" "$CLI" stats --json --days 0 --models </dev/null 2>"$ERR")
    RC=$?
else
    echo "CLI $CLI"
    VER=$(safe nice -n 10 timeout -k 2 10 "$CLI" --version </dev/null 2>/dev/null |
        sed -n '1s/^[^0-9]*\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\).*/\1/p')
    [ -n "$VER" ] && echo "VERSION $VER"
    RAW=$(safe nice -n 10 timeout -k 5 "$TIMEOUT" "$CLI" api experimental.usage.limits </dev/null 2>"$ERR")
    RC=$?
fi

case "$RC" in
    124 | 137 | 143)
        echo "ERROR timeout after ${TIMEOUT}s"
        echo "STATUS $RC"
        exit 0 ;;
esac

if [ "$RC" -ne 0 ]; then
    MSG=$(one_line "$ERR")
    [ -n "$MSG" ] || MSG=$(printf '%s' "$RAW" | head -c 300 | sanitize_line)
    [ -n "$MSG" ] || MSG="opencode exited $RC"
    printf 'ERROR %s\n' "$MSG"
    echo "STATUS $RC"
    exit 0
fi

BODY=$(printf '%s' "$RAW" | tr -d '\r\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
if [ "$MODE" = "stats" ]; then
    case "$BODY" in
        \{*) ;;
        *)
            MSG=$(printf '%s' "$BODY" | head -c 200 | sanitize_line)
            printf 'ERROR response is not stats JSON: %s\n' "$MSG"
            echo "STATUS $RC"
            exit 0 ;;
    esac
    printf 'STATS %s\n' "$BODY"
    echo "STATUS $RC"
    exit 0
fi

case "$BODY" in
    \{*\"data\"*) ;;
    *)
        MSG=$(printf '%s' "$BODY" | head -c 200 | sanitize_line)
        printf 'ERROR response is not usage limits JSON: %s\n' "$MSG"
        echo "STATUS $RC"
        exit 0 ;;
esac

if printf '%s' "$BODY" | grep -Eq '"data"[[:space:]]*:[[:space:]]*null'; then
    echo "SIGNEDOUT"
else
    printf 'LIMITS %s\n' "$BODY"
fi
echo "STATUS $RC"
