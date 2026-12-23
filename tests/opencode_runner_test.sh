#!/bin/sh
# Tests contents/scripts/opencode_usage.sh against tests/fake-opencode.sh.
# Called from tests/runner_test.sh; can also run on its own:
#   sh tests/opencode_runner_test.sh   (exit status 0 when every check passes)

HERE=$(cd "$(dirname "$0")" && pwd -P)
SCRIPT="$HERE/../contents/scripts/opencode_usage.sh"
FAKE="$HERE/fake-opencode.sh"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/opencode-runner-test.XXXXXX") || exit 1
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/run" "$WORK/home"
chmod 700 "$WORK/run"

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $*"; }
check() { # name, condition...
    name=$1; shift
    if "$@"; then ok; else bad "$name"; fi
}
has() { printf '%s\n' "$OUT" | grep -q -- "$1"; }
line() { printf '%s\n' "$OUT" | grep -- "^$1" | head -n 1; }
runs() { [ -f "$WORK/log" ] && wc -l <"$WORK/log" | tr -d ' ' || echo 0; }

runner() {
    env -i PATH=/usr/bin:/bin HOME="$WORK/home" XDG_RUNTIME_DIR="$WORK/run" \
        OPENCODE_USAGE_CLI="${OCLI-$FAKE}" FAKE_LOG="$WORK/log" FAKE_MODE="${MODE:-ok}" \
        FAKE_STATS_MODE="${FAKE_STATS_MODE:-ok}" \
        FAKE_SLEEP="${SLEEP:-2}" OPENCODE_USAGE_TIMEOUT="${TMO:-30}" sh "$SCRIPT" "$@"
}
reset_state() { rm -f "$WORK/log"; }

chmod +x "$FAKE"

# 1. No OpenCode: NOCLI alone
OUT=$(OCLI="$WORK/nonexistent" runner poll)
check "nocli poll" [ "$OUT" = "NOCLI" ]
OUT=$(OCLI="$WORK/nonexistent" runner which)
check "nocli which" [ "$OUT" = "NOCLI" ]

# 2. which mode prints CLI <path>
OUT=$(runner which)
check "which cli" [ "$OUT" = "CLI $FAKE" ]

# 3. Poll ok: CLI, LIMITS one line, STATUS 0; fake checks args and folder
reset_state
OUT=$(runner poll)
check "ok cli line" [ "$(line CLI)" = "CLI $FAKE" ]
check "ok version line" [ "$(line VERSION)" = "VERSION 9.8.7" ]
check "ok limits line" has '^LIMITS {.*"go":'
check "ok limits json" has '"rolling":{"percent":4,"limited":false,"resetsAt":1797701695000}'
check "ok status" [ "$(line STATUS)" = "STATUS 0" ]
check "ok single line result" [ "$(printf '%s\n' "$OUT" | grep -c '^LIMITS ')" = "1" ]
check "ok one run" [ "$(runs)" = "1" ]

# 4. Signed out: SIGNEDOUT, no LIMITS
reset_state
OUT=$(MODE=signedout runner poll)
check "signedout line" has '^SIGNEDOUT$'
check "signedout no limits" sh -c "! printf '%s' \"\$1\" | grep -q '^LIMITS'" _ "$OUT"
check "signedout status" [ "$(line STATUS)" = "STATUS 0" ]

# 5. No Go subscription: still LIMITS (the parser classifies nogo)
reset_state
OUT=$(MODE=nogo runner poll)
check "nogo limits" has '^LIMITS {.*"workspace":'
check "nogo no go field" sh -c "! printf '%s' \"\$1\" | grep -q '\"go\"'" _ "$OUT"
check "nogo status" [ "$(line STATUS)" = "STATUS 0" ]

# 6. Error: one sanitised ERROR line, STATUS 1
reset_state
OUT=$(MODE=error runner poll)
check "error line" has '^ERROR Error: 503 Service Unavailable'
check "error single line" [ "$(printf '%s\n' "$OUT" | grep -c '^ERROR ')" = "1" ]
check "error status" [ "$(line STATUS)" = "STATUS 1" ]
check "error no limits" sh -c "! printf '%s' \"\$1\" | grep -q '^LIMITS'" _ "$OUT"

# 7. Garbage (HTML from the CLI): ERROR, not LIMITS
reset_state
OUT=$(MODE=garbage runner poll)
check "garbage error" has '^ERROR response is not usage limits JSON:'
check "garbage no limits" sh -c "! printf '%s' \"\$1\" | grep -q '^LIMITS'" _ "$OUT"
check "garbage status" [ "$(line STATUS)" = "STATUS 0" ]

# 8. Timeout: ERROR timeout, STATUS 124
reset_state
OUT=$(MODE=slow SLEEP=5 TMO=1 runner poll)
check "timeout error" [ "$(line ERROR)" = "ERROR timeout after 1s" ]
check "timeout status" [ "$(line STATUS)" = "STATUS 124" ]

# 9. Lookup order without the shell: PATH first, then ~/.opencode/bin and ~/.local/bin
reset_state
mkdir -p "$WORK/bin" "$WORK/emptybin" "$WORK/home/.opencode/bin" "$WORK/home/.local/bin"
ln -sf "$FAKE" "$WORK/bin/opencode"
OUT=$(env -i PATH="$WORK/bin:/usr/bin:/bin" HOME="$WORK/home" XDG_RUNTIME_DIR="$WORK/run" \
    OPENCODE_USAGE_HOME_LOOKUP=0 OPENCODE_USAGE_SHELL_LOOKUP=0 /bin/sh "$SCRIPT" which)
check "which on PATH" [ "$OUT" = "CLI $WORK/bin/opencode" ]
OUT=$(env -i PATH="$WORK/emptybin" HOME="$WORK/home" XDG_RUNTIME_DIR="$WORK/run" \
    OPENCODE_USAGE_HOME_LOOKUP=0 OPENCODE_USAGE_SHELL_LOOKUP=0 /bin/sh "$SCRIPT" which)
check "which none with lookup off" [ "$OUT" = "NOCLI" ]
ln -sf "$FAKE" "$WORK/home/.opencode/bin/opencode"
OUT=$(env -i PATH="$WORK/emptybin" HOME="$WORK/home" XDG_RUNTIME_DIR="$WORK/run" \
    OPENCODE_USAGE_SHELL_LOOKUP=0 /bin/sh "$SCRIPT" which)
check "which in ~/.opencode/bin" [ "$OUT" = "CLI $WORK/home/.opencode/bin/opencode" ]

# 10. HOME and shell lookups disabled, no PATH entry: NOCLI
OUT=$(env -i PATH="$WORK/emptybin" HOME="$WORK/nohome" XDG_RUNTIME_DIR="$WORK/run" \
    OPENCODE_USAGE_HOME_LOOKUP=0 OPENCODE_USAGE_SHELL_LOOKUP=0 /bin/sh "$SCRIPT" which)
check "which no home lookup" [ "$OUT" = "NOCLI" ]

# 10b. The user's shell wins over PATH; startup-file noise is ignored
mkdir -p "$WORK/shellbin"
ln -sf "$FAKE" "$WORK/shellbin/opencode"
printf '#!/bin/sh\necho hello from rc\necho "%s"\n' "$WORK/shellbin/opencode" >"$WORK/bash"
chmod +x "$WORK/bash"
OUT=$(env -i PATH="$WORK/bin:/usr/bin:/bin" SHELL="$WORK/bash" HOME="$WORK/home" \
    XDG_RUNTIME_DIR="$WORK/run" sh "$SCRIPT" which)
check "which prefers the user's shell" [ "$OUT" = "CLI $WORK/shellbin/opencode" ]

# 11. Without XDG_RUNTIME_DIR the call runs from /tmp fallback (fake accepts
# /tmp as its runtime folder)
reset_state
OUT=$(env -i PATH=/usr/bin:/bin HOME="$WORK/home" OPENCODE_USAGE_CLI="$FAKE" \
    FAKE_LOG="$WORK/log" FAKE_MODE=ok sh "$SCRIPT" poll)
check "no runtime dir works" [ "$(line STATUS)" = "STATUS 0" ]

# 12. stats mode: STATS <single-line json>, STATUS 0, no api call
reset_state
OUT=$(runner stats)
check "stats line present" has '^STATS {'
check "stats single line" [ "$(printf '%s\n' "$OUT" | grep -c '^STATS ')" = "1" ]
check "stats one output line" [ "$(printf '%s\n' "$OUT" | grep -c '^STATS ')" = "1" ]
check "stats json not split" [ "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" = "2" ]
check "stats content" has '"models":'
check "stats status" [ "$(line STATUS)" = "STATUS 0" ]
check "stats no cli line" sh -c "! printf '%s' \"\$1\" | grep -q '^CLI '" _ "$OUT"
check "stats one call" [ "$(runs)" = "1" ]

# 13. stats mode with no CLI: NOCLI alone
reset_state
OUT=$(OCLI="$WORK/nonexistent" runner stats)
check "stats nocli" [ "$OUT" = "NOCLI" ]

# 14. stats mode error: sanitised and redacted
reset_state
OUT=$(FAKE_STATS_MODE=error runner stats)
check "stats error" has '^ERROR Error: stats failed sk-\*\*\*'
check "stats error secret hidden" sh -c "! printf '%s' \"\$1\" | grep -q SECRET" _ "$OUT"
check "stats error status" [ "$(line STATUS)" = "STATUS 1" ]

# 15. stats mode garbage: ERROR, no STATS
reset_state
OUT=$(FAKE_STATS_MODE=garbage runner stats)
check "stats garbage error" has '^ERROR response is not stats JSON:'
check "stats garbage no stats" sh -c "! printf '%s' \"\$1\" | grep -q '^STATS '" _ "$OUT"
check "stats garbage status" [ "$(line STATUS)" = "STATUS 0" ]

# 16. stats mode empty models: STATS with empty array
reset_state
OUT=$(FAKE_STATS_MODE=empty runner stats)
check "stats empty line" has '^STATS {"models":\[\]}$'
check "stats empty status" [ "$(line STATUS)" = "STATUS 0" ]

echo "opencode_runner_test: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
