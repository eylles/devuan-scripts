#!/bin/sh

# script to select displays
# heavily modified from a luke smith script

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

# menu program to use
menu_bin="dmenu"
# menu program arguments
menu_args="-i"
# menu program prompt argument
menu_argp="-p"

VERBOSE="$_false"

while [ "$#" -gt 0 ]; do
    case "$1" in
        -v|--verbose)
            VERBOSE="$_true"
            shift
            ;;
        --)
            shift
            break
            ;;
        *)
            break
            ;;
    esac
done

DATA_DIR="${XDG_DATA_HOME:-${HOME}/.local/share}/displayselect"
CONF_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/displayselect"

config="${CONF_DIR}/config.rc"

if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -n "${XDG_SESSION_ID:-}" ]; then
    RUNTIME_DIR="${XDG_RUNTIME_DIR}/display/${XDG_SESSION_ID}"
else
    RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}/displayselect"
fi

mkdir -p "$DATA_DIR" "$RUNTIME_DIR" "$CONF_DIR"

if [ -r "$config" ]; then
    . "$config"
else
        cat << __HEREDOC__ > "$config"
# vim: ft=sh
# displayselect config file

# interactive menu configs

# menu program binary to use
menu_bin="$menu_bin"
# menu program arguments
menu_args="$menu_args"
# menu program prompt argument
menu_argp="$menu_argp"
__HEREDOC__
fi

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

# Usage: get_eligible_screens <exclude_internal: $_true|$_false>
get_eligible_screens() {
    exclude_internal="${1:-$_false}"
    if [ "$exclude_internal" -eq "$_true" ] && [ -r "${RUNTIME_DIR}/internal.0" ]; then
        int_out=$(cat "${RUNTIME_DIR}/internal.0")
        printf '%s\n' "$screens" | grep -vx "$int_out"
    else
        printf '%s\n' "$screens"
    fi
}

# Usage: resolve_target <internal|external|output_name> [exclude_internal: $_true|$_false]
resolve_target() {
    target_spec="$1"
    exclude_internal="${2:-$_false}"

    case "$target_spec" in
        internal)
            [ "$exclude_internal" -eq "$_true" ] && return "$_false"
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
        keep="$_false"
        for k in $keep_list; do
            [ "$out" = "$k" ] && keep="$_true" && break
        done
        [ "$keep" -eq "$_false" ] && printf -- '--output %s --off ' "$out"
    done
}

# Usage: emit_state <state_file> <save_flag: $_true|$_false> <args...>
emit_state() {
    file="$1"
    save_flag="$2"
    shift 2

    [ "$save_flag" -eq "$_true" ] && printf '%s\n' "$*" > "${DATA_DIR}/${file}"
    if [ "$VERBOSE" -eq "$_true" ]; then
        printf '[%s] %s: [%s] %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "${0##*/}" "$file" "$*"
    fi
}

postrun() {
    hooks_file="${CONF_DIR}/hooks.sh"
    if [ -r "$hooks_file" ]; then
        . "$hooks_file"
    fi
}

# Usage: apply_single <internal|external|output> [save: $_true|$_false]
apply_single() {
    target=$(resolve_target "$1" "$_false")
    save_flag="${2:-$_true}"
    [ -z "$target" ] && return "$_false"

    off_args=$(get_off_args "$target")
    # shellcheck disable=SC2086
    xrandr --output "$target" --primary --auto --scale 1.0x1.0 $off_args
    emit_state "single" "$save_flag" "single" "$target"
    return "$_true"
}

# Usage: apply_primary_dual <internal|external|output> [left|right] [exclude_internal: $_true|$_false] [save: $_true|$_false]
apply_primary_dual() {
    primary_spec="$1"
    direction="${2:-right}"
    exclude_internal="${3:-$_false}"
    save_flag="${4:-$_true}"

    elig=$(get_eligible_screens "$exclude_internal")
    primary=$(resolve_target "$primary_spec" "$exclude_internal")
    [ -z "$primary" ] && primary=$(printf '%s\n' "$elig" | head -n 1)

    if [ "$primary_spec" = "internal" ] && [ "$exclude_internal" -eq "$_false" ]; then
        secondary=$(resolve_target "external" "$_false")
    elif [ "$primary_spec" = "external" ] && [ "$exclude_internal" -eq "$_false" ]; then
        secondary=$(resolve_target "internal" "$_false")
        [ -z "$secondary" ] && secondary=$(printf '%s\n' "$elig" | grep -vx "$primary" | head -n 1)
    else
        secondary=$(printf '%s\n' "$elig" | grep -vx "$primary" | head -n 1)
    fi

    [ -z "$primary" ] || [ -z "$secondary" ] && return "$_false"

    off_args=$(get_off_args "$primary" "$secondary")
    # shellcheck disable=SC2086
    xrandr --output "$primary" --primary --auto --scale 1.0x1.0 \
           --output "$secondary" --"${direction}-of" "$primary" --auto --scale 1.0x1.0 \
           $off_args

    state_name="dual"
    [ "$exclude_internal" -eq "$_true" ] && state_name="dual_ext"
    emit_state "$state_name" "$save_flag" "extend" "$primary" "$secondary" "$direction"
    return "$_true"
}

# Usage: apply_primary_triple <internal|external|output> [left|right] [exclude_internal: $_true|$_false] [save: $_true|$_false]
apply_primary_triple() {
    primary_spec="$1"
    direction="${2:-right}"
    exclude_internal="${3:-$_false}"
    save_flag="${4:-$_true}"
    opp_dir="left"
    [ "$direction" = "left" ] && opp_dir="right"

    elig=$(get_eligible_screens "$exclude_internal")
    primary=$(resolve_target "$primary_spec" "$exclude_internal")
    [ -z "$primary" ] && primary=$(printf '%s\n' "$elig" | head -n 1)

    # Priority for secondary: internal (if allowed and not primary), then lowest-index external
    if [ "$exclude_internal" -eq "$_false" ] && [ "$primary_spec" != "internal" ] && [ -r "${RUNTIME_DIR}/internal.0" ]; then
        secondary=$(cat "${RUNTIME_DIR}/internal.0")
    else
        secondary=$(printf '%s\n' "$elig" | grep -vx "$primary" | head -n 1)
    fi

    tertiary=$(printf '%s\n' "$elig" | grep -vx "$primary" | grep -vx "$secondary" | head -n 1)

    [ -z "$primary" ] || [ -z "$secondary" ] || [ -z "$tertiary" ] && return "$_false"

    off_args=$(get_off_args "$primary" "$secondary" "$tertiary")
    # shellcheck disable=SC2086
    xrandr --output "$primary" --primary --auto --scale 1.0x1.0 \
           --output "$secondary" --"${direction}-of" "$primary" --auto --scale 1.0x1.0 \
           --output "$tertiary" --"${opp_dir}-of" "$primary" --auto --scale 1.0x1.0 \
           $off_args

    state_name="triple"
    [ "$exclude_internal" -eq "$_true" ] && state_name="triple_ext"
    emit_state "$state_name" "$save_flag" "$primary" "$secondary" "$tertiary" "$direction" "$opp_dir"
    return "$_true"
}

# Wrapper selecting dual vs triple based on eligible screen count
# Usage: apply_primary <internal|external|output> [left|right] [exclude_internal: $_true|$_false] [save: $_true|$_false]
apply_primary() {
    exclude_internal="${3:-$_false}"
    elig_count=$(get_eligible_screens "$exclude_internal" | wc -l)

    if [ "$elig_count" -ge 3 ]; then
        apply_primary_triple "$1" "${2:-right}" "$exclude_internal" "${4:-$_true}"
    elif [ "$elig_count" -eq 2 ]; then
        apply_primary_dual "$1" "${2:-right}" "$exclude_internal" "${4:-$_true}"
    else
        apply_single "$1" "${4:-$_true}"
    fi
}

# Usage: apply_mirror <internal|external|output> [exclude_internal: $_true|$_false] [save: $_true|$_false]
apply_mirror() {
    opt_spec="$1"
    exclude_internal="${2:-$_false}"
    save_flag="${3:-$_true}"

    elig=$(get_eligible_screens "$exclude_internal")
    opt_target=$(resolve_target "$opt_spec" "$exclude_internal")
    [ -z "$opt_target" ] && opt_target=$(printf '%s\n' "$elig" | head -n 1)

    if [ "$opt_spec" = "internal" ] && [ "$exclude_internal" -eq "$_false" ]; then
        other_target=$(resolve_target "external" "$_false")
    elif [ "$opt_spec" = "external" ] && [ "$exclude_internal" -eq "$_false" ]; then
        other_target=$(resolve_target "internal" "$_false")
        [ -z "$other_target" ] && other_target=$(printf '%s\n' "$elig" | grep -vx "$opt_target" | head -n 1)
    else
        other_target=$(printf '%s\n' "$elig" | grep -vx "$opt_target" | head -n 1)
    fi

    [ -z "$opt_target" ] || [ -z "$other_target" ] && return "$_false"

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

    state_name="dual"
    [ "$exclude_internal" -eq "$_true" ] && state_name="dual_ext"
    emit_state "$state_name" "$save_flag" "mirror" "$opt_target" "$other_target"
    return "$_true"
}

# Usage: restore_dual <exclude_internal: $_true|$_false>
restore_dual() {
    exclude_internal="${1:-$_false}"
    elig=$(get_eligible_screens "$exclude_internal")
    state_file="${DATA_DIR}/dual"
    [ "$exclude_internal" -eq "$_true" ] && state_file="${DATA_DIR}/dual_ext"

    if [ -r "$state_file" ]; then
        set -- $(cat "$state_file")
        mode="$1"
        p_out="$2"
        s_out="$3"
        dir="$4"

        if printf '%s\n' "$elig" | grep -qx "$p_out" && \
           printf '%s\n' "$elig" | grep -qx "$s_out"; then
            case "$mode" in
                mirror) apply_mirror "$p_out" "$exclude_internal" "$_false" ;;
                extend) apply_primary_dual "$p_out" "${dir:-right}" "$exclude_internal" "$_false" ;;
            esac
            return $?
        fi
    fi

    # Fallback without clobbering saved interactive preferences
    if [ "$exclude_internal" -eq "$_true" ]; then
        apply_primary_dual "external" "right" "$_true" "$_false"
    else
        apply_primary_dual "internal" "right" "$_false" "$_false"
    fi
}

# Usage: restore_triple <exclude_internal: $_true|$_false>
restore_triple() {
    exclude_internal="${1:-$_false}"
    elig=$(get_eligible_screens "$exclude_internal")
    state_name="triple"
    [ "$exclude_internal" -eq "$_true" ] && state_name="triple_ext"
    state_file="${DATA_DIR}/${state_name}"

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
            emit_state "$state_name" "$_false" "$p_out" "$s_out" "$t_out" "$dir" "$opp_dir"
            return "$_true"
        fi
    fi

    # Fallback without clobbering saved interactive preferences
    if [ "$exclude_internal" -eq "$_true" ]; then
        apply_primary_triple "external" "right" "$_true" "$_false"
    else
        apply_primary_triple "internal" "right" "$_false" "$_false"
    fi
}

# Usage: restore_multi <internal-on|internal-off>
restore_multi() {
    exclude_internal="$_false"
    [ "$1" = "internal-off" ] && exclude_internal="$_true"

    elig=$(get_eligible_screens "$exclude_internal")
    elig_count=$(printf '%s\n' "$elig" | sed '/^$/d' | wc -l)

    case "$elig_count" in
        0)
            # Safety fallback if internal-off was requested with no external screen
            apply_single "internal" "$_false"
            ;;
        1)
            single_out=$(printf '%s\n' "$elig" | head -n 1)
            apply_single "$single_out" "$_false"
            ;;
        2)
            restore_dual "$exclude_internal"
            ;;
        *)
            restore_triple "$exclude_internal"
            ;;
    esac
}

# --- Interactive menu functions ---

# selection menu wrapper
# Usage: <lines to select from> | run_menu "prompt"
run_menu () {
    # shellcheck disable=SC2086
    $menu_bin $menu_args "$menu_argp" "$1"
}

# Usage: twoscreen <exclude_internal: $_true|$_false>
twoscreen() {
    exclude_internal="${1:-$_false}"
    elig=$(get_eligible_screens "$exclude_internal")

    mirror=$(printf "no\nyes" | run_menu "Mirror displays?")
    if [ "$mirror" = "yes" ]; then
        opt=$(printf '%s\n' "$elig" | run_menu "Optimize resolution for:")
        [ -z "$opt" ] && exit "$_false"
        apply_mirror "$opt" "$exclude_internal" "$_true"
    else
        primary=$(printf '%s\n' "$elig" | run_menu "Select primary display:")
        [ -z "$primary" ] && exit "$_false"
        secondary=$(printf '%s\n' "$elig" | grep -vx "$primary")
        direction=$(printf "left\nright" | run_menu "What side of $primary should $secondary be on?")
        [ -z "$direction" ] && exit "$_false"
        apply_primary_dual "$primary" "$direction" "$exclude_internal" "$_true"
    fi
}

# Usage: morescreen <exclude_internal: $_true|$_false>
morescreen() {
    exclude_internal="${1:-$_false}"
    elig=$(get_eligible_screens "$exclude_internal")

    primary=$(printf '%s\n' "$elig" | run_menu "Select primary display:")
    [ -z "$primary" ] && exit "$_false"
    secondary=$(printf '%s\n' "$elig" | grep -vx "$primary" | run_menu "Select secondary display:")
    [ -z "$secondary" ] && exit "$_false"
    direction=$(printf "left\nright" | run_menu "What side of $primary should $secondary be on?")
    [ -z "$direction" ] && exit "$_false"
    tertiary=$(printf '%s\n' "$elig" | grep -vx "$primary" | grep -vx "$secondary" | run_menu "Select third display:")
    [ -z "$tertiary" ] && exit "$_false"

    opp_dir=$(printf "left\nright" | grep -vx "$direction")
    off_args=$(get_off_args "$primary" "$secondary" "$tertiary")
    # shellcheck disable=SC2086
    xrandr --output "$primary" --primary --auto --scale 1.0x1.0 \
           --output "$secondary" --"${direction}-of" "$primary" --auto --scale 1.0x1.0 \
           --output "$tertiary" --"${opp_dir}-of" "$primary" --auto --scale 1.0x1.0 \
           $off_args

    state_name="triple"
    [ "$exclude_internal" -eq "$_true" ] && state_name="triple_ext"
    emit_state "$state_name" "$_true" "$primary" "$secondary" "$tertiary" "$direction" "$opp_dir"
}

# Usage: multimon <exclude_internal: $_true|$_false>
multimon() {
    exclude_internal="${1:-$_false}"
    elig=$(get_eligible_screens "$exclude_internal")
    case "$(printf '%s\n' "$elig" | wc -l)" in
        2) twoscreen "$exclude_internal" ;;
        *) morescreen "$exclude_internal" ;;
    esac
}

interactive_menu() {
    if [ "$(printf '%s\n' "$screens" | wc -l)" -lt 2 ]; then
        apply_single "$screens" "$_true"
        postrun
        notify-send "💻 Only one screen detected." "Using it in its optimal settings..."
        exit "$_true"
    fi

    ext_count=$(get_eligible_screens "$_true" | sed '/^$/d' | wc -l)
    menu_opts=$(printf "%s\nmulti-monitor" "$screens")
    if [ "$ext_count" -ge 2 ] && [ -r "${RUNTIME_DIR}/internal.0" ]; then
        menu_opts=$(printf "%s\nmulti-monitor (external only)" "$menu_opts")
    fi
    menu_opts=$(printf "%s\nmanual selection" "$menu_opts")

    chosen=$(printf '%s\n' "$menu_opts" | run_menu "Select display arrangement:") || exit "$_true"
    case "$chosen" in
        "manual selection") arandr ; exit "$_true" ;;
        "multi-monitor") multimon "$_false" ;;
        "multi-monitor (external only)") multimon "$_true" ;;
        *) apply_single "$chosen" "$_true" ;;
    esac
}

# --- Main Entrypoint ---

classify_displays

case "${1:-}" in
    "")
        interactive_menu
        ;;
    single)
        [ -z "${2:-}" ] && { printf 'Usage: %s [-v] single <internal|external>\n' "$0" >&2; exit "$_error"; }
        apply_single "$2" "$_true"
        ;;
    primary)
        [ -z "${2:-}" ] && { printf 'Usage: %s [-v] primary <internal|external> [left|right]\n' "$0" >&2; exit "$_error"; }
        apply_primary "$2" "${3:-right}" "$_false" "$_true"
        ;;
    mirror)
        [ -z "${2:-}" ] && { printf 'Usage: %s [-v] mirror <internal|external>\n' "$0" >&2; exit "$_error"; }
        apply_mirror "$2" "$_false" "$_true"
        ;;
    dual)
        exclude="$_false"
        [ "${2:-}" = "internal-off" ] && exclude="$_true"
        restore_dual "$exclude"
        ;;
    triple)
        exclude="$_false"
        [ "${2:-}" = "internal-off" ] && exclude="$_true"
        restore_triple "$exclude"
        ;;
    multi)
        case "${2:-internal-on}" in
            internal-on|internal-off)
                restore_multi "${2:-internal-on}"
                ;;
            *)
                printf 'Usage: %s [-v] multi [internal-on|internal-off]\n' "$0" >&2
                exit "$_error"
                ;;
        esac
        ;;
    *)
        printf 'Usage: %s [-v|--verbose] [single|primary|mirror|dual|triple|multi] [args...]\n' "$0" >&2
        exit "$_error"
        ;;
esac

postrun
exit "$_true"
