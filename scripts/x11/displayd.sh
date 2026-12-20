#!/bin/sh
# displayd - X11 display & lid state daemon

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
    # Kill background monitor subshells on exit
    kill 0 2>/dev/null
}
trap cleanup EXIT INT TERM

# Apply initial state on startup
apply_layout

# Stream udev DRM events and ACPI lid events
{
    udevadm monitor --udev --subsystem-match=drm &
    acpi_listen &
    wait
} | while IFS= read -r line; do
    case "$line" in
        *drm*|*button/lid*)
            apply_layout
            ;;
    esac
done
