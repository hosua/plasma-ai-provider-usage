#!/bin/bash

PLUGIN_ID="org.kde.plasma.claudeusage"
INSTALL_DIR="$HOME/.local/share/plasma/plasmoids/$PLUGIN_ID"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

RESTART_PLASMA=1
for arg in "$@"; do
    case "$arg" in
        --no-restart) RESTART_PLASMA=0 ;;
        -h|--help)
            echo "Usage: $0 [--no-restart]"
            echo "Installs the AI Usage widget. Restarts a running Plasma session unless --no-restart is given."
            exit 0
            ;;
    esac
done

print_restart_hint() {
    echo ""
    echo "Restart Plasma to apply changes:"
    echo "  kquitapp6 plasmashell && kstart plasmashell"
}

echo "Installing AI Usage widget..."

# Start from a clean contents/ so files removed from the widget (e.g. old
# scripts) do not stay behind in the installed copy
if ! mkdir -p "$INSTALL_DIR"; then
    echo "Failed to create $INSTALL_DIR" >&2
    exit 1
fi
if ! rm -rf "$INSTALL_DIR/contents"; then
    echo "Failed to remove $INSTALL_DIR/contents" >&2
    exit 1
fi
if ! cp -r "$SCRIPT_DIR/contents" "$INSTALL_DIR/"; then
    echo "Failed to copy contents/ to $INSTALL_DIR" >&2
    exit 1
fi
if ! cp "$SCRIPT_DIR/metadata.json" "$INSTALL_DIR/"; then
    echo "Failed to copy metadata.json to $INSTALL_DIR" >&2
    exit 1
fi

echo "Installed to $INSTALL_DIR"

if [ "$RESTART_PLASMA" -eq 1 ] \
        && command -v kquitapp6 >/dev/null 2>&1 \
        && command -v kstart >/dev/null 2>&1 \
        && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] \
        && { [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ]; } \
        && pgrep -x plasmashell >/dev/null 2>&1; then
    echo "Restarting Plasma..."
    if ! kquitapp6 plasmashell >/dev/null 2>&1; then
        echo "Could not ask Plasma to quit." >&2
        print_restart_hint
        exit 1
    fi
    waited=0
    while pgrep -x plasmashell >/dev/null 2>&1 && [ "$waited" -lt 10 ]; do
        sleep 1
        waited=$((waited + 1))
    done
    if pgrep -x plasmashell >/dev/null 2>&1; then
        echo "Plasma did not exit within 10 seconds; not starting another instance." >&2
        print_restart_hint
        exit 1
    fi
    # kstart detaches, and the background + disown guarantees the script exits
    kstart plasmashell >/dev/null 2>&1 </dev/null &
    disown 2>/dev/null || true
else
    print_restart_hint
fi
