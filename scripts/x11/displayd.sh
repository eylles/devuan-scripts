#!/bin/sh
# displayd - X11 display & lid state daemon

# unix command line compatible booleans

# Type: int
# value: 0
_true=0
# Type: int
# value: 1
_false=1

# error exit

# Type: int
# value: 2
_error=2

if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -n "${XDG_SESSION_ID:-}" ]; then
    RUNTIME_DIR="${XDG_RUNTIME_DIR}/display/${XDG_SESSION_ID}"
else
    RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}/displayselect"
fi

CONF_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/displayd"
hooks_file="${CONF_DIR}/hooks.sh"

mkdir -p "$RUNTIME_DIR"
mkdir -p "$CONF_DIR"
EVENT_FIFO="${RUNTIME_DIR}/displayd.fifo"
QUEUE_FILE="${RUNTIME_DIR}/queue"
MY_PID_FILE="${RUNTIME_DIR}/displayd.pid"
INSTANCE_PID=""

MY_PID="${$}"
MY_NAME="${0##*/}"

if [ -r "$MY_PID_FILE" ]; then
    INSTANCE_PID="$(cat "$MY_PID_FILE")"
    if [ -n "$INSTANCE_PID" ] && [ "$MY_PID" -ne "$INSTANCE_PID" ] && kill -0 "$INSTANCE_PID" 2>/dev/null; then
        printf '[%s] %s %s: %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$MY_NAME" "$MY_PID" \
            "another instance of $MY_NAME with pid '$INSTANCE_PID' is already running!" >&2
        exit "$_error"
    fi
fi

printf '%s\n' "$MY_PID" > "$MY_PID_FILE"
if [ "${DISPLAYD_RELOADED:-$_false}" -eq "$_true" ]; then
    printf '[%s] %s %s: %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$MY_NAME" "$MY_PID" "reloaded"
else
    printf '[%s] %s %s: %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$MY_NAME" "$MY_PID" "started"
fi

UDEV_PID=""
ACPI_PID=""
READER_PID=""

# Daemon lifecycle states

# Type: int
# value: 0
STATE_RUNNING=0
# Type: int
# value: 1
STATE_EXIT=1
# Type: int
# value: 2
STATE_RELOAD=2
# Type: int
# current daemon state, one of:
# STATE_RUNNING: 0
# STATE_EXIT: 1
# STATE_RELOAD: 2
DAEMON_STATE="$STATE_RUNNING"

get_lid_state() {
    for lid in /proc/acpi/button/lid/*/state; do
        [ -r "$lid" ] || continue
        case "$(cat "$lid")" in
            *closed*) printf 'closed\n'; return "$_true" ;;
            *open*)   printf 'open\n';   return "$_true" ;;
        esac
    done
    printf 'open\n'
    return "$_true"
}

is_external_connected() {
    for status_file in /sys/class/drm/card*-*/status; do
        [ -r "$status_file" ] || continue
        case "$status_file" in
            *eDP*|*LVDS*) continue ;;
        esac
        if [ "$(cat "$status_file")" = "connected" ]; then
            return "$_true"
        fi
    done
    return "$_false"
}

apply_layout() {
    if is_external_connected; then
        if [ "$(get_lid_state)" = "closed" ]; then
            displayselect.sh -v multi internal-off
        else
            displayselect.sh -v multi internal-on
        fi
    else
        displayselect.sh -v single internal
    fi
    if [ -r "$hooks_file" ]; then
        . "$hooks_file"
    fi
}

ipcHandler() {
    case "$1" in
        "BOOT_SWEEP")
            rm -f "$QUEUE_FILE"
            ;;
        *)
            # Settle window so burst DRM/ACPI events accumulate as .work files
            sleep 0.5
            ;;
    esac

    need_apply="$_false"
    for active_work_file in "${QUEUE_FILE}."*.work; do
        if [ -f "$active_work_file" ]; then
            need_apply="$_true"
            rm -f "$active_work_file"
        fi
    done

    case "$1" in
        "BOOT_SWEEP")
            need_apply="$_false"
            ;;
    esac

    if [ "$need_apply" -eq "$_true" ]; then
        apply_layout
    fi
}

nudge() {
    kill -USR1 "$MY_PID" 2>/dev/null
}

cleanup_resources() {
    [ -n "$READER_PID" ] && kill -TERM "$READER_PID" 2>/dev/null
    [ -n "$UDEV_PID" ] && kill -TERM "$UDEV_PID" 2>/dev/null
    [ -n "$ACPI_PID" ] && kill -TERM "$ACPI_PID" 2>/dev/null
    wait "$READER_PID" "$UDEV_PID" "$ACPI_PID" 2>/dev/null
    exec 3>&- 2>/dev/null
    rm -f "$MY_PID_FILE" "$EVENT_FIFO" "${QUEUE_FILE}" "${QUEUE_FILE}."*.work
}

handle_exit() {
    DAEMON_STATE="$STATE_EXIT"
}

handle_reload() {
    DAEMON_STATE="$STATE_RELOAD"
}

ipcHandler "BOOT_SWEEP"
trap 'ipcHandler' USR1
trap 'handle_exit' EXIT INT TERM QUIT
trap 'handle_reload' HUP USR2

# Recreate a clean FIFO for event multiplexing
rm -f "$EVENT_FIFO"
mkfifo -m 600 "$EVENT_FIFO"

# Apply initial state on fresh startup (skip redundant flicker on HUP/USR2 reload)
if [ "${DISPLAYD_RELOADED:-$_false}" -ne "$_true" ]; then
    sleep 0.5
    apply_layout
fi
unset DISPLAYD_RELOADED

# Start hardware monitors as direct children so $! captures their exact PIDs
udevadm monitor --udev --subsystem-match=drm </dev/null >"$EVENT_FIFO" 2>/dev/null &
UDEV_PID=$!

acpi_listen </dev/null >"$EVENT_FIFO" 2>/dev/null &
ACPI_PID=$!

# Background FIFO reader modeled after shed's daemon_cycle
(
    WORK_COUNTER=0
    # Open FIFO read-write on FD 3 so read never hits EOF if one writer restarts
    exec 3<>"$EVENT_FIFO"
    while [ -p "$EVENT_FIFO" ]; do
        if IFS= read -r RawInput <&3; then
            case "$RawInput" in
                *drm*|*button/lid*)
                    printf '%s\n' "$RawInput" > "$QUEUE_FILE"
                    WORK_COUNTER=$((WORK_COUNTER + 1))
                    work_file="${QUEUE_FILE}.${WORK_COUNTER}.work"
                    mv "$QUEUE_FILE" "$work_file"
                    nudge
                    ;;
            esac
        fi
    done
) &
READER_PID=$!

# Main event loop yielding via POSIX wait
while [ "$DAEMON_STATE" -eq "$STATE_RUNNING" ] && [ -p "$EVENT_FIFO" ]; do
    wait "$READER_PID" 2>/dev/null
done

# Reset traps before tearing down resources
trap - EXIT INT TERM QUIT HUP USR1 USR2
cleanup_resources

if [ "$DAEMON_STATE" -eq "$STATE_RELOAD" ]; then
    export DISPLAYD_RELOADED="$_true"
    exec "$0" "$@"
fi

exit "$_true"
