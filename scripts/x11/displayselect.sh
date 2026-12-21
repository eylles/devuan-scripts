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

# Usage: get_eligible_screens <exclude_internal: 0|1>
get_eligible_screens() {
    exclude_internal="${1:-0}"
    if [ "$exclude_internal" -eq 1 ] && [ -r "${RUNTIME_DIR}/internal.0" ]; then
        int_out=$(cat "${RUNTIME_DIR}/internal.0")
        printf '%s\n' "$screens" | grep -vx "$int_out"
    else
        printf '%s\n' "$screens"
    fi
}

# Usage: resolve_target <internal|external|output_name> [exclude_internal: 0|1]
resolve_target() {
    target_spec="$1"
    exclude_internal="${2:-0}"

    case "$target_spec" in
        internal)
            [ "$exclude_internal" -eq 1 ] && return 1
            [ -r "${RUNTIME_DIR}/internal.0" ] && cat "${RUNTIME_DIR}/internal.0"
            ;;
        external)
            [ -r "${RUNTIME_DIR}/external.0" ] && cat "${RUNTIME_DIR}/external.0"
            ;;
        *)
            printf '%s\n' "$target_spec"
            ;;
    esac
}

# Generates "--output <name> --off" for all outputs except those passed as arguments
get_off_args() {
    keep_list="$*"
    for out in $(printf '%s\n' "$allposs" | awk '{print $1}'); do
        keep=0
        for k in $keep_list; do
            [ "$out" = "$k" ] && keep=1 && break
        done
        [ "$keep" -eq 0 ] && printf -- '--output %s --off ' "$out"
    done
}

# Usage: save_state <state_file> <args...>
save_state() {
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

# Usage: apply_single <internal|external|output> [save: 0|1]
apply_single() {
    target=$(resolve_target "$1" 0)
    save_flag="${2:-1}"
    [ -z "$target" ] && return 1

    off_args=$(get_off_args "$target")
    # shellcheck disable=SC2086
    xrandr --output "$target" --primary --auto --scale 1.0x1.0 $off_args
    [ "$save_flag" -eq 1 ] && save_state "single" "single" "$target"
}

# Usage: apply_primary_dual <internal|external|output> [left|right] [exclude_internal: 0|1] [save: 0|1]
apply_primary_dual() {
    primary_spec="$1"
    direction="${2:-right}"
    exclude_internal="${3:-0}"
    save_flag="${4:-1}"

    elig=$(get_eligible_screens "$exclude_internal")
    primary=$(resolve_target "$primary_spec" "$exclude_internal")
    [ -z "$primary" ] && primary=$(printf '%s\n' "$elig" | head -n 1)

    if [ "$primary_spec" = "internal" ] && [ "$exclude_internal" -eq 0 ]; then
        secondary=$(resolve_target "external" 0)
    elif [ "$primary_spec" = "external" ] && [ "$exclude_internal" -eq 0 ]; then
        secondary=$(resolve_target "internal" 0)
        [ -z "$secondary" ] && secondary=$(printf '%s\n' "$elig" | grep -vx "$primary" | head -n 1)
    else
        secondary=$(printf '%s\n' "$elig" | grep -vx "$primary" | head -n 1)
    fi

    [ -z "$primary" ] || [ -z "$secondary" ] && return 1

    off_args=$(get_off_args "$primary" "$secondary")
    # shellcheck disable=SC2086
    xrandr --output "$primary" --primary --auto --scale 1.0x1.0 \
           --output "$secondary" --"${direction}-of" "$primary" --auto --scale 1.0x1.0 \
           $off_args

    if [ "$save_flag" -eq 1 ]; then
        state_name="dual"
        [ "$exclude_internal" -eq 1 ] && state_name="dual_ext"
        save_state "$state_name" "extend" "$primary" "$secondary" "$direction"
    fi
}

# Usage: apply_primary_triple <internal|external|output> [left|right] [exclude_internal: 0|1] [save: 0|1]
apply_primary_triple() {
    primary_spec="$1"
    direction="${2:-right}"
    exclude_internal="${3:-0}"
    save_flag="${4:-1}"
    opp_dir="left"
    [ "$direction" = "left" ] && opp_dir="right"

    elig=$(get_eligible_screens "$exclude_internal")
    primary=$(resolve_target "$primary_spec" "$exclude_internal")
    [ -z "$primary" ] && primary=$(printf '%s\n' "$elig" | head -n 1)

    # Priority for secondary: internal (if allowed and not primary), then lowest-index external
    if [ "$exclude_internal" -eq 0 ] && [ "$primary_spec" != "internal" ] && [ -r "${RUNTIME_DIR}/internal.0" ]; then
        secondary=$(cat "${RUNTIME_DIR}/internal.0")
    else
        secondary=$(printf '%s\n' "$elig" | grep -vx "$primary" | head -n 1)
    fi

    tertiary=$(printf '%s\n' "$elig" | grep -vx "$primary" | grep -vx "$secondary" | head -n 1)

    [ -z "$primary" ] || [ -z "$secondary" ] || [ -z "$tertiary" ] && return 1

    off_args=$(get_off_args "$primary" "$secondary" "$tertiary")
    # shellcheck disable=SC2086
    xrandr --output "$primary" --primary --auto --scale 1.0x1.0 \
           --output "$secondary" --"${direction}-of" "$primary" --auto --scale 1.0x1.0 \
           --output "$tertiary" --"${opp_dir}-of" "$primary" --auto --scale 1.0x1.0 \
           $off_args

    if [ "$save_flag" -eq 1 ]; then
        state_name="triple"
        [ "$exclude_internal" -eq 1 ] && state_name="triple_ext"
        save_state "$state_name" "$primary" "$secondary" "$tertiary" "$direction" "$opp_dir"
    fi
}

# Wrapper selecting dual vs triple based on eligible screen count
# Usage: apply_primary <internal|external|output> [left|right] [exclude_internal: 0|1] [save: 0|1]
apply_primary() {
    exclude_internal="${3:-0}"
    elig_count=$(get_eligible_screens "$exclude_internal" | wc -l)

    if [ "$elig_count" -ge 3 ]; then
        apply_primary_triple "$1" "${2:-right}" "$exclude_internal" "${4:-1}"
    elif [ "$elig_count" -eq 2 ]; then
        apply_primary_dual "$1" "${2:-right}" "$exclude_internal" "${4:-1}"
    else
        apply_single "$1" "${4:-1}"
    fi
}

# Usage: apply_mirror <internal|external|output> [exclude_internal: 0|1] [save: 0|1]
apply_mirror() {
    opt_spec="$1"
    exclude_internal="${2:-0}"
    save_flag="${3:-1}"

    elig=$(get_eligible_screens "$exclude_internal")
    opt_target=$(resolve_target "$opt_spec" "$exclude_internal")
    [ -z "$opt_target" ] && opt_target=$(printf '%s\n' "$elig" | head -n 1)

    if [ "$opt_spec" = "internal" ] && [ "$exclude_internal" -eq 0 ]; then
        other_target=$(resolve_target "external" 0)
    elif [ "$opt_spec" = "external" ] && [ "$exclude_internal" -eq 0 ]; then
        other_target=$(resolve_target "internal" 0)
        [ -z "$other_target" ] && other_target=$(printf '%s\n' "$elig" | grep -vx "$opt_target" | head -n 1)
    else
        other_target=$(printf '%s\n' "$elig" | grep -vx "$opt_target" | head -n 1)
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

    if [ "$save_flag" -eq 1 ]; then
        state_name="dual"
        [ "$exclude_internal" -eq 1 ] && state_name="dual_ext"
        save_state "$state_name" "mirror" "$opt_target" "$other_target"
    fi
}

# Usage: restore_dual <exclude_internal: 0|1>
restore_dual() {
    exclude_internal="${1:-0}"
    elig=$(get_eligible_screens "$exclude_internal")
    state_file="${DATA_DIR}/dual"
    [ "$exclude_internal" -eq 1 ] && state_file="${DATA_DIR}/dual_ext"

    if [ -r "$state_file" ]; then
        set -- $(cat "$state_file")
        mode="$1"
        p_out="$2"
        s_out="$3"
        dir="$4"

        if printf '%s\n' "$elig" | grep -qx "$p_out" && \
           printf '%s\n' "$elig" | grep -qx "$s_out"; then
            case "$mode" in
                mirror) apply_mirror "$p_out" "$exclude_internal" 0 ;;
                extend) apply_primary_dual "$p_out" "${dir:-right}" "$exclude_internal" 0 ;;
            esac
            return $?
        fi
    fi

    # Fallback without clobbering saved interactive preferences
    if [ "$exclude_internal" -eq 1 ]; then
        apply_primary_dual "external" "right" 1 0
    else
        apply_primary_dual "internal" "right" 0 0
    fi
}

# Usage: restore_triple <exclude_internal: 0|1>
restore_triple() {
    exclude_internal="${1:-0}"
    elig=$(get_eligible_screens "$exclude_internal")
    state_file="${DATA_DIR}/triple"
    [ "$exclude_internal" -eq 1 ] && state_file="${DATA_DIR}/triple_ext"

    if [ -r "$state_file" ]; then
        set -- $(cat "$state_file")
        p_out="$1"
        s_out="$2"
        t_out="$3"
        dir="$4"
        opp_dir="$5"

        if printf '%s\n' "$elig" | grep -qx "$p_out" && \
           printf '%s\n' "$elig" | grep -qx "$s_out" && \
           printf '%s\n' "$elig" | grep -qx "$t_out"; then
            off_args=$(get_off_args "$p_out" "$s_out" "$t_out")
            # shellcheck disable=SC2086
            xrandr --output "$p_out" --primary --auto --scale 1.0x1.0 \
                   --output "$s_out" --"${dir}-of" "$p_out" --auto --scale 1.0x1.0 \
                   --output "$t_out" --"${opp_dir}-of" "$p_out" --auto --scale 1.0x1.0 \
                   $off_args
            return 0
        fi
    fi

    # Fallback without clobbering saved interactive preferences
    if [ "$exclude_internal" -eq 1 ]; then
        apply_primary_triple "external" "right" 1 0
    else
        apply_primary_triple "internal" "right" 0 0
    fi
}

# Usage: restore_multi <internal-on|internal-off>
restore_multi() {
    exclude_internal=0
    [ "$1" = "internal-off" ] && exclude_internal=1

    elig=$(get_eligible_screens "$exclude_internal")
    elig_count=$(printf '%s\n' "$elig" | sed '/^$/d' | wc -l)

    case "$elig_count" in
        0)
            # Safety fallback if internal-off was requested with no external screen
            apply_single "internal" 0
            ;;
        1)
            single_out=$(printf '%s\n' "$elig" | head -n 1)
            apply_single "$single_out" 0
            ;;
        2)
            restore_dual "$exclude_internal"
            ;;
        *)
            restore_triple "$exclude_internal"
            ;;
    esac
}

# --- Interactive dmenu functions ---

# Usage: twoscreen <exclude_internal: 0|1>
twoscreen() {
    exclude_internal="${1:-0}"
    elig=$(get_eligible_screens "$exclude_internal")

    mirror=$(printf "no\nyes" | dmenu -i -p "Mirror displays?")
    if [ "$mirror" = "yes" ]; then
        opt=$(printf '%s\n' "$elig" | dmenu -i -p "Optimize resolution for:")
        [ -z "$opt" ] && exit 1
        apply_mirror "$opt" "$exclude_internal" 1
    else
        primary=$(printf '%s\n' "$elig" | dmenu -i -p "Select primary display:")
        [ -z "$primary" ] && exit 1
        secondary=$(printf '%s\n' "$elig" | grep -vx "$primary")
        direction=$(printf "left\nright" | dmenu -i -p "What side of $primary should $secondary be on?")
        [ -z "$direction" ] && exit 1
        apply_primary_dual "$primary" "$direction" "$exclude_internal" 1
    fi
}

# Usage: morescreen <exclude_internal: 0|1>
morescreen() {
    exclude_internal="${1:-0}"
    elig=$(get_eligible_screens "$exclude_internal")

    primary=$(printf '%s\n' "$elig" | dmenu -i -p "Select primary display:")
    [ -z "$primary" ] && exit 1
    secondary=$(printf '%s\n' "$elig" | grep -vx "$primary" | dmenu -i -p "Select secondary display:")
    [ -z "$secondary" ] && exit 1
    direction=$(printf "left\nright" | dmenu -i -p "What side of $primary should $secondary be on?")
    [ -z "$direction" ] && exit 1
    tertiary=$(printf '%s\n' "$elig" | grep -vx "$primary" | grep -vx "$secondary" | dmenu -i -p "Select third display:")
    [ -z "$tertiary" ] && exit 1

    opp_dir=$(printf "left\nright" | grep -vx "$direction")
    off_args=$(get_off_args "$primary" "$secondary" "$tertiary")
    # shellcheck disable=SC2086
    xrandr --output "$primary" --primary --auto --scale 1.0x1.0 \
           --output "$secondary" --"${direction}-of" "$primary" --auto --scale 1.0x1.0 \
           --output "$tertiary" --"${opp_dir}-of" "$primary" --auto --scale 1.0x1.0 \
           $off_args

    state_name="triple"
    [ "$exclude_internal" -eq 1 ] && state_name="triple_ext"
    save_state "$state_name" "$primary" "$secondary" "$tertiary" "$direction" "$opp_dir"
}

# Usage: multimon <exclude_internal: 0|1>
multimon() {
    exclude_internal="${1:-0}"
    elig=$(get_eligible_screens "$exclude_internal")
    case "$(printf '%s\n' "$elig" | wc -l)" in
        2) twoscreen "$exclude_internal" ;;
        *) morescreen "$exclude_internal" ;;
    esac
}

interactive_menu() {
    if [ "$(printf '%s\n' "$screens" | wc -l)" -lt 2 ]; then
        apply_single "$screens" 1
        postrun
        notify-send "💻 Only one screen detected." "Using it in its optimal settings..."
        exit 0
    fi

    ext_count=$(get_eligible_screens 1 | sed '/^$/d' | wc -l)
    menu_opts=$(printf "%s\nmulti-monitor" "$screens")
    if [ "$ext_count" -ge 2 ] && [ -r "${RUNTIME_DIR}/internal.0" ]; then
        menu_opts=$(printf "%s\nmulti-monitor (external only)" "$menu_opts")
    fi
    menu_opts=$(printf "%s\nmanual selection" "$menu_opts")

    chosen=$(printf '%s\n' "$menu_opts" | dmenu -i -p "Select display arrangement:") || exit 0
    case "$chosen" in
        "manual selection") arandr ; exit 0 ;;
        "multi-monitor") multimon 0 ;;
        "multi-monitor (external only)") multimon 1 ;;
        *) apply_single "$chosen" 1 ;;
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
        apply_single "$2" 1
        ;;
    primary)
        [ -z "${2:-}" ] && { printf 'Usage: %s primary <internal|external> [left|right]\n' "$0" >&2; exit 2; }
        apply_primary "$2" "${3:-right}" 0 1
        ;;
    mirror)
        [ -z "${2:-}" ] && { printf 'Usage: %s mirror <internal|external>\n' "$0" >&2; exit 2; }
        apply_mirror "$2" 0 1
        ;;
    dual)
        exclude=0
        [ "${2:-}" = "internal-off" ] && exclude=1
        restore_dual "$exclude"
        ;;
    triple)
        exclude=0
        [ "${2:-}" = "internal-off" ] && exclude=1
        restore_triple "$exclude"
        ;;
    multi)
        case "${2:-internal-on}" in
            internal-on|internal-off)
                restore_multi "${2:-internal-on}"
                ;;
            *)
                printf 'Usage: %s multi [internal-on|internal-off]\n' "$0" >&2
                exit 2
                ;;
        esac
        ;;
    *)
        printf 'Usage: %s [single|primary|mirror|dual|triple|multi] [args...]\n' "$0" >&2
        exit 2
        ;;
esac

postrun
