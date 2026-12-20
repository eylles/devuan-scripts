#!/bin/sh
# displayd - X11 display & lid state daemon

if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -n "${XDG_SESSION_ID:-}" ]; then
    RUNTIME_DIR="${XDG_RUNTIME_DIR}/display/${XDG_SESSION_ID}"
else
    RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}/displayselect"
fi

mkdir -p "$RUNTIME_DIR"
EVENT_FIFO="${RUNTIME_DIR}/displayd.fifo"

UDEV_PID=""
ACPI_PID=""

get_lid_state() {
    for lid in /proc/acpi/button/lid/*/state; do
        [ -r "$lid" ] || continue
        case "$(cat "$lid")" in
            *closed*) printf 'closed\n'; return 0 ;;
            *open*)   printf 'open\n';   return 0 ;;
        esac
    done
    printf 'open\n'
}

is_external_connected() {
    for status_file in /sys/class/drm/card*-*/status; do
        [ -r "$status_file" ] || continue
        case "$status_file" in
            *eDP*|*LVDS*) continue ;;
        esac
        if [ "$(cat "$status_file")" = "connected" ]; then
            return 0
        fi
    done
    return 1
}

apply_layout() {
    # Allow DRM/EDID negotiation to settle after hotplug
    sleep 0.5
    if is_external_connected; then
        if [ "$(get_lid_state)" = "closed" ]; then
            displayselect.sh single external
        else
            displayselect.sh dual
        fi
    else
        displayselect.sh single internal
    fi
}

cleanup() {
    trap - EXIT INT TERM HUP QUIT
    [ -n "$UDEV_PID" ] && kill -TERM "$UDEV_PID" 2>/dev/null
    [ -n "$ACPI_PID" ] && kill -TERM "$ACPI_PID" 2>/dev/null
    rm -f "$EVENT_FIFO"
    exit 0
}

trap cleanup EXIT INT TERM HUP QUIT

# Recreate a clean FIFO for event multiplexing
rm -f "$EVENT_FIFO"
mkfifo -m 600 "$EVENT_FIFO"

# Apply initial state on startup
apply_layout

# Start monitors as direct children of displayd so $! captures their exact PIDs
udevadm monitor --udev --subsystem-match=drm </dev/null >"$EVENT_FIFO" 2>/dev/null &
UDEV_PID=$!

acpi_listen </dev/null >"$EVENT_FIFO" 2>/dev/null &
ACPI_PID=$!

# Open the FIFO read-write on FD 3 so read never hits EOF if one writer restarts
exec 3<>"$EVENT_FIFO"

while IFS= read -r line <&3; do
    case "$line" in
        *drm*|*button/lid*)
            apply_layout
            ;;
    esac
done
