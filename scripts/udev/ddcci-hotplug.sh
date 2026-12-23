#!/bin/sh
# /usr/local/sbin/ddcci-hotplug.sh

PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
LOCKDIR="/run/ddcci-hotplug.lock"
RUNDIR="/run/ddcci-devices"
LOGFILE="${RUNDIR}/hotplug.log"

# Prevent concurrent udev runs
if ! mkdir "$LOCKDIR" 2>/dev/null; then
    exit 0
fi
trap 'rmdir "$LOCKDIR"' EXIT

mkdir -p "$RUNDIR"

# Keep log under 500 lines
if [ -f "$LOGFILE" ] && [ "$(wc -l < "$LOGFILE")" -ge 500 ]; then
    tail -n 250 "$LOGFILE" > "${LOGFILE}.tmp" && mv -f "${LOGFILE}.tmp" "$LOGFILE"
fi

log () {
    printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOGFILE"
}

register_device () {
    bus="$1"
    dev_bus="$2"
    max_attempts=5
    attempt=0
    seconds=1

    while [ "$attempt" -lt "$max_attempts" ]; do
        attempt_num=$((attempt + 1))

        # Instantiate 0x37 if not already registered
        if [ ! -e "${dev_bus}/${bus}-0037" ]; then
            if printf 'ddcci 0x37\n' > "${dev_bus}/new_device" 2>/dev/null; then
                : > "${RUNDIR}/${bus}.ddcci"
                log "i2c-${bus}: instantiated 0x37 (attempt ${attempt_num})"
                sleep "$seconds"
            fi
        fi

        # If ddcci device exists but ddcci_backlight hasn't bound yet, retry bind directly
        if [ -e "/sys/bus/ddcci/devices/ddcci${bus}" ] && [ ! -e "/sys/class/backlight/ddcci${bus}" ]; then
            log "i2c-${bus}: retrying ddcci-backlight bind (attempt ${attempt_num})"
            printf 'ddcci%s\n' "$bus" > /sys/bus/ddcci/drivers/ddcci-backlight/bind 2>/dev/null
            sleep "$seconds"
        fi

        if [ -e "/sys/class/backlight/ddcci${bus}" ]; then
            log "i2c-${bus}: backlight /sys/class/backlight/ddcci${bus} ready"
            return 0
        fi

        # Only delete and recreate 0x37 if the parent ddcci device itself failed to probe
        if [ ! -e "/sys/bus/ddcci/devices/ddcci${bus}" ] && [ -e "${dev_bus}/${bus}-0037" ]; then
            log "i2c-${bus}: parent ddcci${bus} missing, deleting 0x37 to retry"
            printf '0x37\n' > "${dev_bus}/delete_device" 2>/dev/null
            rm -f "${RUNDIR}/${bus}.ddcci"
        fi

        attempt=$((attempt + 1))
        seconds=$((seconds + attempt))
        log "increasing sleep seconds to '$seconds' for next attempt"
        sleep "$seconds"
    done

    log "i2c-${bus}: failed to register backlight after $max_attempts attempts"
    return 1
}

unregister_device () {
    bus="$1"
    dev_bus="$2"
    if [ -e "/sys/bus/ddcci/drivers/ddcci-backlight/ddcci${bus}" ]; then
        printf 'ddcci%s\n' "$bus" > /sys/bus/ddcci/drivers/ddcci-backlight/unbind 2>/dev/null
        log "i2c-${bus}: unbound ddcci${bus} from ddcci-backlight"
    fi
    if [ -e "${dev_bus}/${bus}-0037" ]; then
        if printf '0x37\n' > "${dev_bus}/delete_device" 2>/dev/null; then
            rm -f "${RUNDIR}/${bus}.ddcci"
            log "i2c-${bus}: deleted 0x37 and removed marker"
        else
            log "i2c-${bus}: failed to delete 0x37"
        fi
    else
        rm -f "${RUNDIR}/${bus}.ddcci"
        log "i2c-${bus}: device already absent, removed stale marker"
    fi
}

is_display_bus () {
    dev_bus="$1"
    parent_path="$(readlink -f "${dev_bus}/device" 2>/dev/null)"
    case "$parent_path" in
        */drm/*) return 0 ;;
    esac

    # Fallback check on adapter name for drivers that attach I2C directly to PCI
    case "$(cat "${dev_bus}/name" 2>/dev/null)" in
        AMDGPU*|i915*|xe*|nouveau*|*drm*|*DP*|*DDC*|*aux*) return 0 ;;
    esac

    return 1
}

log "hotplug handler called, waiting for /sys/class/drm status files to update"
# Allow DRM connector status files to update after hotplug event
sleep 5

# Check if any external DRM connector (HDMI or DP) is currently connected
external_connected=0
for status_file in /sys/class/drm/card*-HDMI-*/status /sys/class/drm/card*-DP-*/status; do
    [ -r "$status_file" ] || continue
    if [ "$(cat "$status_file")" = "connected" ]; then
        external_connected=1
        break
    fi
done

log "hotplug event: external_connected=${external_connected}"

if [ "$external_connected" -eq 1 ]; then
    # Load modules on demand with delay=800 for slower DDC/CI scalers
    modprobe i2c-dev 2>/dev/null
    modprobe ddcci delay=800 2>/dev/null
    modprobe ddcci_backlight 2>/dev/null

    # Allow DRM/I2C buses a brief moment to settle after hotplug
    sleep 2

    # Force registration on 0x37 for active display I2C buses if not already bound
    for dev in /dev/i2c-*; do
        [ -c "$dev" ] || continue
        bus="${dev#/dev/i2c-}"
        sys_bus="/sys/bus/i2c/devices/i2c-${bus}"

        # Skip non-display I2C buses (SMBus, touchpad, battery, etc.)
        is_display_bus "$sys_bus" || continue

        # Skip devices with registered backlight subdirs
        [ -e "/sys/class/backlight/ddcci${bus}" ] && continue

        if command -v i2cdetect >/dev/null 2>&1; then
            if i2cdetect -y -r "$bus" 0x37 0x37 2>/dev/null | grep -q "37"; then
                log "i2c-${bus}: detected 0x37 response"
                register_device "$bus" "$sys_bus"
            fi
        else
            register_device "$bus" "$sys_bus"
        fi
    done
else
    # Only delete devices that this script manually instantiated
    for marker in "${RUNDIR}"/*.ddcci; do
        [ -e "$marker" ] || continue
        bus="${marker##*/}"               # ${bus}.ddcci
        bus="${bus%.ddcci}"               # ${bus}
        sys_bus="/sys/bus/i2c/devices/i2c-${bus}"

        unregister_device "$bus" "$sys_bus"
    done
fi
