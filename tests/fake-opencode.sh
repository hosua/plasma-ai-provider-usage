#!/bin/sh
# Stand-in for the opencode CLI, for tests/opencode_runner_test.sh.
#
#   FAKE_MODE        ok (default) | signedout | nogo | error | garbage | slow
#   FAKE_STATS_MODE  ok (default) | error | garbage | empty
#   FAKE_LOG         file that gets one line per call (run or stats)
#   FAKE_SLEEP       seconds a "slow" run takes (default 2)
#
# A call from outside the runtime folder exits 97; wrong arguments exit 98,
# so a test notices when either changes.

MODE=${FAKE_MODE:-ok}

RUNTIME=${XDG_RUNTIME_DIR:-/tmp}
if [ "$(pwd -P)" != "$(cd "$RUNTIME" 2>/dev/null && pwd -P)" ]; then
    echo "fake-opencode: not run from the runtime folder" >&2
    exit 97
fi

# The version lookup is not logged: the tests count usage and stats calls
if [ "$#" -eq 1 ] && [ "$1" = "--version" ]; then
    echo "opencode v9.8.7"
    exit 0
fi

KIND=
if [ "$#" -eq 2 ] && [ "$1" = "api" ] && [ "$2" = "experimental.usage.limits" ]; then
    KIND=api
elif [ "$#" -eq 5 ] && [ "$1" = "stats" ] && [ "$2" = "--json" ] && [ "$3" = "--days" ] \
        && [ "$4" = "0" ] && [ "$5" = "--models" ]; then
    KIND=stats
else
    echo "fake-opencode: unexpected arguments: $*" >&2
    exit 98
fi

if [ "$KIND" = "stats" ]; then
    [ -n "$FAKE_LOG" ] && echo "stats" >>"$FAKE_LOG"
    case "${FAKE_STATS_MODE:-ok}" in
        error)
            echo "Error: stats failed sk-STATSSECRET" >&2
            exit 1 ;;
        garbage)
            echo '<!doctype html><html><body>not json</body></html>' ;;
        empty)
            echo '{"models":[]}' ;;
        ok)
            cat <<'JSON'
{
  "range": {"from": 0, "to": 1},
  "models": [
    {"model": {"id": "deepseek-v4.1-flash", "providerID": "opencode-go", "variant": "default"},
     "steps": 10,
     "tokens": {"input": 100, "output": 20, "reasoning": 30, "cache": {"read": 5, "write": 1}},
     "cost": 0},
    {"model": {"id": "opus", "providerID": "claude-agent", "variant": "medium"},
     "steps": 2,
     "tokens": {"input": 10, "output": 5, "reasoning": 2, "cache": {"read": 1, "write": 0}},
     "cost": 0}
  ]
}
JSON
            ;;
        *)
            echo "fake-opencode: unknown stats mode ${FAKE_STATS_MODE}" >&2
            exit 96 ;;
    esac
    exit 0
fi

[ -n "$FAKE_LOG" ] && echo "run" >>"$FAKE_LOG"

case "$MODE" in
    slow) sleep "${FAKE_SLEEP:-2}" ;;
esac

case "$MODE" in
    signedout)
        echo '{"location":{"directory":"/home/user"},"data":null}' ;;
    nogo)
        echo '{"location":{"directory":"/home/user"},"data":{"workspace":{"id":"org_000","name":"Personal","usageURL":"https://opencode.ai/console/org_000/activity/overview"},"budgets":[]}}' ;;
    error)
        echo 'Error: 503 Service Unavailable' >&2
        echo '    at usage (server.ts:1)' >&2
        exit 1 ;;
    garbage)
        echo '<!doctype html><html><body>not json</body></html>' ;;
    ok | slow)
        echo '{"location":{"directory":"/home/user"},"data":{"workspace":{"id":"org_000","name":"Personal","usageURL":"https://opencode.ai/console/org_000/activity/overview"},"go":{"rolling":{"percent":4,"limited":false,"resetsAt":1797701695000},"weekly":{"percent":2,"limited":false,"resetsAt":1797811200000},"monthly":{"percent":1,"limited":false,"resetsAt":1800326661000}},"budgets":[]}}' ;;
    *)
        echo "fake-opencode: unknown mode $MODE" >&2
        exit 96 ;;
esac
exit 0
