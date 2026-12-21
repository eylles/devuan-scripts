#!/bin/sh
# displayd - X11 display & lid state daemon

if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -n "${XDG_SESSION_ID:-}" ]; then
    RUNTIME_DIR="${XDG_RUNTIME_DIR}/display/${XDG_SESSION_ID}"
else
    RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}/displayselect"
fi

mkdir -p "$RUNTIME_DIR"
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
        exit 2
    fi
fi

printf '%s\n' "$MY_PID" > "$MY_PID_FILE"
printf '[%s] %s %s: %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$MY_NAME" "$MY_PID" "started"

UDEV_PID=""
ACPI_PID=""
READER_PID=""
STOP_DAEMON=0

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

    need_apply=0
    for active_work_file in "${QUEUE_FILE}."*.work; do
        if [ -f "$active_work_file" ]; then
            need_apply=1
            rm -f "$active_work_file"
        fi
    done

    case "$1" in
        "BOOT_SWEEP")
            need_apply=1
            ;;
    esac

    if [ "$need_apply" -eq 1 ]; then
        apply_layout
    fi
}

nudge() {
    kill -USR1 "$MY_PID" 2>/dev/null
}

cleanup() {
    trap - EXIT INT TERM HUP QUIT
    STOP_DAEMON=1
    [ -n "$READER_PID" ] && kill -TERM "$READER_PID" 2>/dev/null
    [ -n "$UDEV_PID" ] && kill -TERM "$UDEV_PID" 2>/dev/null
    [ -n "$ACPI_PID" ] && kill -TERM "$ACPI_PID" 2>/dev/null
    rm -f "$MY_PID_FILE" "$EVENT_FIFO" "${QUEUE_FILE}" "${QUEUE_FILE}."*.work
    exit 0
}

ipcHandler "BOOT_SWEEP"
trap 'ipcHandler' USR1
trap 'cleanup' EXIT INT TERM HUP QUIT

# Recreate a clean FIFO for event multiplexing
rm -f "$EVENT_FIFO"
mkfifo -m 600 "$EVENT_FIFO"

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
while [ "$STOP_DAEMON" -eq 0 ] && [ -p "$EVENT_FIFO" ]; do
    wait "$READER_PID" 2>/dev/null
done

cleanup
