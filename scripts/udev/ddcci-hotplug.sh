#!/bin/sh
# /usr/local/sbin/ddcci-hotplug.sh

PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
LOCKDIR="/run/ddcci-hotplug.lock"
RUNDIR="/run/ddcci-devices"

# Prevent concurrent udev runs
if ! mkdir "$LOCKDIR" 2>/dev/null; then
    exit 0
fi
trap 'rmdir "$LOCKDIR"' EXIT

register_device () {
    bus="$1"
    dev_bus="$2"
    attempt=0

    while [ "$attempt" -lt 4 ]; do
        # Instantiate 0x37 if not already registered
        if [ ! -e "${dev_bus}/${bus}-0037" ]; then
            if printf 'ddcci 0x37\n' > "${dev_bus}/new_device" 2>/dev/null; then
                : > "${RUNDIR}/${bus}.ddcci"
                sleep 1
            fi
        fi

        # If ddcci device exists but ddcci_backlight hasn't bound yet, retry bind directly
        if [ -e "/sys/bus/ddcci/devices/ddcci${bus}" ] && [ ! -e "/sys/class/backlight/ddcci${bus}" ]; then
            printf 'ddcci%s\n' "$bus" > /sys/bus/ddcci/drivers/ddcci-backlight/bind 2>/dev/null
            sleep 1
        fi

        if [ -e "/sys/class/backlight/ddcci${bus}" ]; then
            return 0
        fi

        # Only delete and recreate 0x37 if the parent ddcci device itself failed to probe
        if [ ! -e "/sys/bus/ddcci/devices/ddcci${bus}" ] && [ -e "${dev_bus}/${bus}-0037" ]; then
            printf '0x37\n' > "${dev_bus}/delete_device" 2>/dev/null
            rm -f "${RUNDIR}/${bus}.ddcci"
        fi

        attempt=$((attempt + 1))
        sleep 1
    done

    return 1
}

unregister_device () {
    bus="$1"
    dev_bus="$2"
    if [ -e "/sys/bus/ddcci/drivers/ddcci-backlight/ddcci${bus}" ]; then
        printf 'ddcci%s\n' "$bus" > /sys/bus/ddcci/drivers/ddcci-backlight/unbind 2>/dev/null
    fi
    if [ -e "${dev_bus}/${bus}-0037" ]; then
        if printf '0x37\n' > "${dev_bus}/delete_device" 2>/dev/null; then
            rm -f "${RUNDIR}/${bus}.ddcci"
        fi
    else
        rm -f "${RUNDIR}/${bus}.ddcci"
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

# Allow DRM connector status files to update after hotplug event
sleep 1

# Check if any external DRM connector (HDMI or DP) is currently connected
external_connected=0
for status_file in /sys/class/drm/card*-HDMI-*/status /sys/class/drm/card*-DP-*/status; do
    [ -r "$status_file" ] || continue
    if [ "$(cat "$status_file")" = "connected" ]; then
        external_connected=1
        break
    fi
done

if [ "$external_connected" -eq 1 ]; then
    mkdir -p "$RUNDIR"

    # Load modules on demand with delay=200 for slower DDC/CI scalers
    modprobe i2c-dev 2>/dev/null
    modprobe ddcci delay=200 2>/dev/null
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

        # skip devices with registered backlight subdirs
        [ -e "/sys/class/backlight/ddcci${bus}" ] && continue

        if command -v i2cdetect >/dev/null 2>&1; then
            if i2cdetect -y -r "$bus" 0x37 0x37 2>/dev/null | grep -q "37"; then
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
