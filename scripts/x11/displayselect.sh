#!/bin/sh

# script to select displays
# heavily modified from a luke smith script

DATA_DIR="${XDG_DATA_HOME:-${HOME}/.local/share}/displayselect"
CONF_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/displayselect"

if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -n "${XDG_SESSION_ID:-}" ]; then
    RUNTIME_DIR="${XDG_RUNTIME_DIR}/display/${XDG_SESSION_ID}"
else
    RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}/displayselect"
fi

mkdir -p "$DATA_DIR" "$RUNTIME_DIR"

# Probe xrandr once
allposs=$(xrandr -q | grep "connected")
screens=$(printf '%s\n' "$allposs" | awk '/ connected/ {print $1}')

classify_displays() {
    # Clear previous ephemeral mappings
    rm -f "${RUNTIME_DIR}"/internal.* "${RUNTIME_DIR}"/external.*

    int_idx=0
    ext_idx=0

    for out in $screens; do
        case "$out" in
            eDP*|LVDS*)
                printf '%s\n' "$out" > "${RUNTIME_DIR}/internal.${int_idx}"
                int_idx=$((int_idx + 1))
                ;;
            *)
                printf '%s\n' "$out" > "${RUNTIME_DIR}/external.${ext_idx}"
                ext_idx=$((ext_idx + 1))
                ;;
        esac
    done
}

resolve_target() {
    # Resolves "internal", "external", or a literal output name (e.g., HDMI-1)
    case "$1" in
        internal)
            [ -r "${RUNTIME_DIR}/internal.0" ] && cat "${RUNTIME_DIR}/internal.0"
            ;;
        external)
            [ -r "${RUNTIME_DIR}/external.0" ] && cat "${RUNTIME_DIR}/external.0"
            ;;
        *)
            printf '%s\n' "$1"
            ;;
    esac
}

get_off_args() {
    # Generates "--output <name> --off" for all outputs except those passed as arguments
    keep_list="$*"
    for out in $(printf '%s\n' "$allposs" | awk '{print $1}'); do
        keep=0
        for k in $keep_list; do
            [ "$out" = "$k" ] && keep=1 && break
        done
        [ "$keep" -eq 0 ] && printf -- '--output %s --off ' "$out"
    done
}

save_state() {
    # Usage: save_state <single|dual|multi> <args...>
    file="$1"
    shift
    printf '%s\n' "$*" > "${DATA_DIR}/${file}"
}

postrun() {
    hooks_file="${CONF_DIR}/hooks.sh"
    if [ -r "$hooks_file" ]; then
        . "$hooks_file"
    fi
}

apply_single() {
    target=$(resolve_target "$1")
    [ -z "$target" ] && return 1

    off_args=$(get_off_args "$target")
    # shellcheck disable=SC2086
    xrandr --output "$target" --primary --auto --scale 1.0x1.0 $off_args
    save_state "single" "single" "$target"
}

apply_primary_dual() {
    primary=$(resolve_target "$1")
    direction="${2:-right}"

    if [ "$1" = "internal" ]; then
        secondary=$(resolve_target "external")
    elif [ "$1" = "external" ]; then
        secondary=$(resolve_target "internal")
    else
        secondary=$(printf '%s\n' "$screens" | grep -vx "$primary" | head -n 1)
    fi

    [ -z "$primary" ] || [ -z "$secondary" ] && return 1

    off_args=$(get_off_args "$primary" "$secondary")
    # shellcheck disable=SC2086
    xrandr --output "$primary" --primary --auto --scale 1.0x1.0 \
           --output "$secondary" --"${direction}-of" "$primary" --auto --scale 1.0x1.0 \
           $off_args

    save_state "dual" "extend" "$primary" "$secondary" "$direction"
}

apply_mirror() {
    opt_target=$(resolve_target "$1")
    if [ "$1" = "internal" ]; then
        other_target=$(resolve_target "external")
    elif [ "$1" = "external" ]; then
        other_target=$(resolve_target "internal")
    else
        other_target=$(printf '%s\n' "$screens" | grep -vx "$opt_target" | head -n 1)
    fi

    [ -z "$opt_target" ] || [ -z "$other_target" ] && return 1

    res_opt=$(xrandr --query | sed -n "/^${opt_target} connected/,/\+/p" | tail -n 1 | awk '{print $1}')
    res_oth=$(xrandr --query | sed -n "/^${other_target} connected/,/\+/p" | tail -n 1 | awk '{print $1}')

    res_opt_x=${res_opt%x*}
    res_opt_y=${res_opt#*x}
    res_oth_x=${res_oth%x*}
    res_oth_y=${res_oth#*x}

    scale_x=$(printf '%s / %s\n' "$res_opt_x" "$res_oth_x" | bc -l)
    scale_y=$(printf '%s / %s\n' "$res_opt_y" "$res_oth_y" | bc -l)

    off_args=$(get_off_args "$opt_target" "$other_target")
    # shellcheck disable=SC2086
    xrandr --output "$opt_target" --primary --auto --scale 1.0x1.0 \
           --output "$other_target" --auto --same-as "$opt_target" --scale "${scale_x}x${scale_y}" \
           $off_args

    save_state "dual" "mirror" "$opt_target" "$other_target"
}

restore_dual() {
    if [ -r "${DATA_DIR}/dual" ]; then
        set -- $(cat "${DATA_DIR}/dual")
        mode="$1"
        p_out="$2"
        s_out="$3"
        dir="$4"

        # Verify both saved outputs are currently connected
        if printf '%s\n' "$screens" | grep -qx "$p_out" && \
           printf '%s\n' "$screens" | grep -qx "$s_out"; then
            case "$mode" in
                mirror) apply_mirror "$p_out" ;;
                extend) apply_primary_dual "$p_out" "${dir:-right}" ;;
            esac
            return $?
        fi
    fi

    # Default fallback if no saved dual state exists or outputs changed
    apply_primary_dual "internal" "right"
}

restore_multi() {
    if [ -r "${DATA_DIR}/multi" ]; then
        set -- $(cat "${DATA_DIR}/multi")
        p_out="$1"
        s_out="$2"
        t_out="$3"
        dir="$4"
        opp_dir="$5"

        if printf '%s\n' "$screens" | grep -qx "$p_out" && \
           printf '%s\n' "$screens" | grep -qx "$s_out" && \
           printf '%s\n' "$screens" | grep -qx "$t_out"; then
            off_args=$(get_off_args "$p_out" "$s_out" "$t_out")
            # shellcheck disable=SC2086
            xrandr --output "$p_out" --primary --auto \
                   --output "$s_out" --"${dir}-of" "$p_out" --auto \
                   --output "$t_out" --"${opp_dir}-of" "$p_out" --auto \
                   $off_args
            return 0
        fi
    fi
    return 1
}

# --- Interactive dmenu functions ---

twoscreen() {
    mirror=$(printf "no\nyes" | dmenu -i -p "Mirror displays?")
    if [ "$mirror" = "yes" ]; then
        external=$(printf '%s\n' "$screens" | dmenu -i -p "Optimize resolution for:")
        [ -z "$external" ] && exit 1
        apply_mirror "$external"
    else
        primary=$(printf '%s\n' "$screens" | dmenu -i -p "Select primary display:")
        [ -z "$primary" ] && exit 1
        secondary=$(printf '%s\n' "$screens" | grep -vx "$primary")
        direction=$(printf "left\nright" | dmenu -i -p "What side of $primary should $secondary be on?")
        [ -z "$direction" ] && exit 1
        apply_primary_dual "$primary" "$direction"
    fi
}

morescreen() {
    primary=$(printf '%s\n' "$screens" | dmenu -i -p "Select primary display:")
    [ -z "$primary" ] && exit 1
    secondary=$(printf '%s\n' "$screens" | grep -vx "$primary" | dmenu -i -p "Select secondary display:")
    [ -z "$secondary" ] && exit 1
    direction=$(printf "left\nright" | dmenu -i -p "What side of $primary should $secondary be on?")
    [ -z "$direction" ] && exit 1
    tertiary=$(printf '%s\n' "$screens" | grep -vx "$primary" | grep -vx "$secondary" | dmenu -i -p "Select third display:")
    [ -z "$tertiary" ] && exit 1

    opp_dir=$(printf "left\nright" | grep -vx "$direction")
    off_args=$(get_off_args "$primary" "$secondary" "$tertiary")
    # shellcheck disable=SC2086
    xrandr --output "$primary" --primary --auto \
           --output "$secondary" --"${direction}-of" "$primary" --auto \
           --output "$tertiary" --"${opp_dir}-of" "$primary" --auto \
           $off_args

    save_state "multi" "$primary" "$secondary" "$tertiary" "$direction" "$opp_dir"
}

multimon() {
    case "$(printf '%s\n' "$screens" | wc -l)" in
        2) twoscreen ;;
        *) morescreen ;;
    esac
}

interactive_menu() {
    if [ "$(printf '%s\n' "$screens" | wc -l)" -lt 2 ]; then
        apply_single "$screens"
        postrun
        notify-send "💻 Only one screen detected." "Using it in its optimal settings..."
        exit 0
    fi

    chosen=$(printf "%s\nmulti-monitor\nmanual selection" "$screens" | dmenu -i -p "Select display arrangement:") || exit 0
    case "$chosen" in
        "manual selection") arandr ; exit 0 ;;
        "multi-monitor") multimon ;;
        *) apply_single "$chosen" ;;
    esac
}

# --- Main Entrypoint ---

classify_displays

case "${1:-}" in
    "")
        interactive_menu
        ;;
    single)
        [ -z "${2:-}" ] && { printf 'Usage: %s single <internal|external>\n' "$0" >&2; exit 2; }
        apply_single "$2"
        ;;
    primary)
        [ -z "${2:-}" ] && { printf 'Usage: %s primary <internal|external> [left|right]\n' "$0" >&2; exit 2; }
        apply_primary_dual "$2" "${3:-right}"
        ;;
    mirror)
        [ -z "${2:-}" ] && { printf 'Usage: %s mirror <internal|external>\n' "$0" >&2; exit 2; }
        apply_mirror "$2"
        ;;
    dual)
        restore_dual
        ;;
    multi)
        restore_multi
        ;;
    *)
        printf 'Usage: %s [single|primary|mirror|dual|multi] [internal|external]\n' "$0" >&2
        exit 2
        ;;
esac

postrun
