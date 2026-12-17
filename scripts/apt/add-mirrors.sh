#!/bin/sh

myname=${0##*/}

# Return type: string
# Usage: trim_string "   example   string    "
# Out:   "example   string"
trim_string() {
    # Remove all leading white-space.
    # '${1%%[![:space:]]*}': Strip everything but leading white-space.
    # '${1#${XXX}}': Remove the white-space from the start of the string.
    trim=${1#${1%%[![:space:]]*}}

    # Remove all trailing white-space.
    # '${trim##*[![:space:]]}': Strip everything but trailing white-space.
    # '${trim%${XXX}}': Remove the white-space from the end of the string.
    trim=${trim%${trim##*[![:space:]]}}

    printf '%s\n' "$trim"
}

# Usage: lwc "EXAMPLE String"
# Out:   "example string"
lwc () {
    printf '%s\n' "$1" | tr '[:upper:]' '[:lower:]'
}

b_spacer="#################"
b_middle="###################"
distro_str_D=" Distribution Info "
distro_str_t="Type"
distro_str_d="Description"
. /etc/os-release
distro_type="$ID"
distro_name="$PRETTY_NAME"

distro_info () {
    # print distro info
    printf '%s%s%s\n'   "$b_spacer" "$distro_str_D" "$b_spacer"
    printf '# %11s: %-36s #\n' "$distro_str_t" "$distro_type"
    printf '# %11s: %-36s #\n' "$distro_str_d" "$distro_name"
    printf '%s%s%s\n'   "$b_spacer" "$b_middle" "$b_spacer"
    printf '\n'
}

# Type: int
# value: 0
btrue=0
# Type: int
# value: 1
bfalse=1

# which type of sources should we generate
# available: traditional, modern, both
sources_type="traditional"

add_traditional_sources=""
add_modern_sources=""

# return type: int
# usage: is_true_string "string"
is_true_string () {
    if [ -z "$1" ]; then
        return $bfalse
    else
        case "$1" in
            [Yy][Ee][Ss]|[Tt][Rr][Uu][Ee])
                return $btrue
                ;;
            [Nn][Oo]|[Ff][Aa][Ll][Ss][Ee])
                return $bfalse
                ;;
        esac
    fi
}

######################
# devuan suite names #
######################

dev_otab=daedalus
dev_stab=excalibur
dev_test=freia
dev_unst=ceres


######################
# debian suite names #
######################

deb_otab=bookworm
deb_stab=trixie
deb_test=forky
deb_unst=sid

######################
# mirror urls to use #
######################

# devuan
dev_urls=""
dev_urls="${dev_urls} deb.devuan.nz"
dev_urls="${dev_urls} deb.devuan.org"

# debian
deb_urls=""
deb_urls="${deb_urls} ftp.nz.debian.org"
deb_urls="${deb_urls} deb.debian.org"

# mirror name urls, ie: deb.debian.org
urls=""
# archive type, "debian" for debian and "merged" for devuan
archive=""
# old-stable suite, ie bookworm or daedalus
u_otab=""
# stable suite, ie bookworm or daedalus
u_stab=""
# testing suite, ie trixie or excalibur
u_test=""
# unstable suite, ie sid or ceres
u_unst=""

case "${distro_type}" in
    debian)
        urls=${deb_urls}
        archive="debian"
        u_otab="$deb_otab"
        u_stab="$deb_stab"
        u_test="$deb_test"
        u_unst="$deb_unst"
    ;;
    devuan)
        urls=${dev_urls}
        archive="merged"
        u_otab="$dev_otab"
        u_stab="$dev_stab"
        u_test="$dev_test"
        u_unst="$dev_unst"
    ;;
esac

# Usage: printurl "domain" "suite" "suffix"
# Examples:
#   domain: deb.debian.org
#   suite:  bookworm
#   suffix: backports
printurl () {
    # domain
    d="${1}"
    # suite
    s="${2}"
    # suffix
    u=""
    arch_path="${archive}"
    if [ -n "${3}" ]; then
        u="-${3}"
        if [ "${distro_type}" = "debian" ] && [ "${3}" = "security" ]; then
            d="security.debian.org"
            arch_path="debian-security"
        fi
    fi
    printf '%s\n'     "deb http://${d}/${arch_path} ${s}${u} main contrib non-free non-free-firmware"
    printf '%s\n' "deb-src http://${d}/${arch_path} ${s}${u} main contrib non-free non-free-firmware"
}

# Usage: print_deb_url "$mirror" "$suite"
# Suite: stable, testing, unstable
# Mirror: deb mirror url like: deb.devuan.org
print_deb_url () {
    printf '\n'
    case ${2} in
        unstable)
            printf '%s\n' "# mirror ${1}"
            printurl "${1}" "${u_unst}"
        ;;
        testing)
            printf '%s\n' "# mirror ${1}"
            printurl "${1}" "${u_test}"
        ;;
        stable)
            printf '%s\n' "# mirror ${1}"
            printurl "${1}" "${u_stab}"
            printurl "${1}" "${u_stab}" "security"
            printurl "${1}" "${u_stab}" "updates"
            printurl "${1}" "${u_stab}" "proposed-updates"
            printurl "${1}" "${u_stab}" "backports"
        ;;
        old-stable)
            printf '%s\n' "# mirror ${1}"
            printurl "${1}" "${u_otab}"
            printurl "${1}" "${u_otab}" "security"
            printurl "${1}" "${u_otab}" "updates"
            printurl "${1}" "${u_otab}" "backports"
        ;;
    esac
}

# Usage: printstanza "domain" "suite" suffixes
# Examples:
#   domain: deb.debian.org
#   suite:  bookworm
#   suffixes: backports security
printstanza () {
    # domain
    d="${1}"
    shift
    # suite
    s="${1}"
    shift
    suites="${s}"
    while [ "$#" -gt 0 ]; do
        suites="${suites} ${s}-${1}"
        shift
    done
    printf '%s: %s\n' "Types" "deb deb-src"
    printf '%s: %s\n' "URIs" "http://${d}/${archive}"
    printf '%s: %s\n' "Suites" "${suites}"
    printf '%s: %s\n' "Components" "main contrib non-free non-free-firmware"
    printf '%s: %s\n' "Signed-By" "/usr/share/keyrings/${distro_type}-archive-keyring.gpg"

}

# Usage: print_deb_stanza "$mirror" "$suite"
# Suite: stable, testing, unstable, old-stable
# Mirror: deb mirror url like: deb.devuan.org
print_deb_stanza () {
    printf '\n'
    case ${2} in
        unstable)
            printf '%s\n' "# mirror ${1}"
            printstanza "${1}" "${u_unst}"
        ;;
        testing)
            printf '%s\n' "# mirror ${1}"
            printstanza "${1}" "${u_test}"
        ;;
        stable)
            printf '%s\n' "# mirror ${1}"
            if [ "${distro_type}" = "debian" ]; then
                printstanza "${1}" "${u_stab}" "updates" "proposed-updates" "backports"
                printf '\n'
                printf '%s: %s\n' "Types" "deb deb-src"
                printf '%s: %s\n' "URIs" "http://debian.org"
                printf '%s: %s\n' "Suites" "${u_stab}-security"
                printf '%s: %s\n' "Components" "main contrib non-free non-free-firmware"
                printf '%s: %s\n' "Signed-By" "/usr/share/keyrings/${distro_type}-archive-keyring.gpg"
            else
                printstanza "${1}" "${u_stab}" "security" "updates" "proposed-updates" "backports"
            fi
        ;;
        old-stable)
            printf '%s\n' "# mirror ${1}"
            if [ "${distro_type}" = "debian" ]; then
                printstanza "${1}" "${u_otab}" "updates" "backports"
                printf '\n'
                printf '%s: %s\n' "Types" "deb deb-src"
                printf '%s: %s\n' "URIs" "http://debian.org"
                printf '%s: %s\n' "Suites" "${u_otab}-security"
                printf '%s: %s\n' "Components" "main contrib non-free non-free-firmware"
                printf '%s: %s\n' "Signed-By" "/usr/share/keyrings/${distro_type}-archive-keyring.gpg"
            else
                printstanza "${1}" "${u_otab}" "security" "updates" "backports"
            fi
        ;;
    esac
}

# Usage: apt_sources "suite" "type"
# Suite: old-stable, stable, testing, unstable
# Type:  traditional, modern
apt_sources () {
    case ${1} in
        unstable)
            suite=unstable
        ;;
        testing)
            suite=testing
        ;;
        stable)
            suite=stable
        ;;
        old-stable)
            suite=old-stable
        ;;
    esac
    echo "#############################"
    printf '# %s %10s %s #\n' "${distro_type}" "${suite}" "sources"
    echo "#############################"
    for mirror in ${urls}; do
        case "$2" in
            "modern")
                print_deb_stanza "$mirror" "$suite"
                ;;
            *)
                print_deb_url "$mirror" "$suite"
                ;;
        esac
    done
}

show_usage () {
    printf '%s\n'   "Usage:"
    printf '\t%s\n' "${myname} [SUITE] | debug [SUITE] | help"
}

# Usage: show_help
show_help () {
    printf '%s\n'   "${myname}: add more mirrors to your devuan or debian install"
    show_usage
    printf '%s\n'   "[SUITE]:"
    printf '\t%s\n' "the standard debian suites stable, testing and unstable are supported"
    printf '\t%s\n' "as arguments as well as the debian and devuan specific codenames for"
    printf '\t%s\n' "such suites can be used without any issue."
    printf '\t%s\n' "Note however that the actual suite name written to the mirrors at"
    printf '\t%s\n' "/etc/apt/sources.list WILL be the current codenames as defined"
    printf '\t%s\n' "by the script's internal variables, which are:"
    printf '\t%s\n' "for devuan:"
    printf '\t\t%s\n' "\$dev_otab: ${dev_otab}"
    printf '\t\t%s\n' "\$dev_stab: ${dev_stab}"
    printf '\t\t%s\n' "\$dev_test: ${dev_test}"
    printf '\t\t%s\n' "\$dev_unst: ${dev_unst}"
    printf '\t%s\n' "for debian:"
    printf '\t\t%s\n' "\$deb_otab: ${deb_otab}"
    printf '\t\t%s\n' "\$deb_stab: ${deb_stab}"
    printf '\t\t%s\n' "\$deb_test: ${deb_test}"
    printf '\t\t%s\n' "\$deb_unst: ${deb_unst}"
    printf '\n'
    printf '\t%s\n' "by default only 2 repos are added:"
    printf '\t%s\n' "for devuan: deb.devuan.nz and deb.devuan.org"
    printf '\t%s\n' "for debian: ftp.nz.debian.org and deb.debian.org"
    printf '\t%s\n' "to add more repos create a file in \$XDG_CONFIG_HOME/${distro_type}/mirrors"
    printf '\t%s\n' "and inside specify your mirror's URL only in the format:"
    printf '\t\t%s\n' "urls=\"\${urls} deb.devuan.org\""
    printf '\t%s\n' "this way the script can simply append your configured mirror urls to"
    printf '\t%s\n' "the default ones."
    printf '\n'
    printf '\t%s\n' "by default only traditional one line sources are added:"
    printf '\t%s\n' "to also add modern DEB822 sources along your traditional"
    printf '\t%s\n' "sources edit your mirrors config file and set the variable"
    printf '\t\t%s\n' "sources_type"
    printf '\t%s\n' "to true like so: 'sources_type=both'"
    printf '\t%s\n' "the supported values are: traditional, modern and both"
    printf '\t%s\n' "if unset or set to an unsupported value we fallback to traditional"
}

# Return type: shell boolean from grep
# Usage: is_usrmerge_installed
is_usrmerge_installed () {
    [ -L /bin ] || dpkg -l usrmerge | grep -q '^ii'
}

# Return type: shell boolean
# Usage: is_old_stable "suite"
is_old_stable () {
    retval=$bfalse
    case "$1" in
        old-stable)
            retval=$btrue
            ;;
    esac
    return $retval
}

# Usage: show_sources "suite"
# Suite: old-stable, stable, testing, unstable
show_sources () {
    suite="$1"
    shift
    if is_true_string "$add_traditional_sources"; then
        apt_sources "$suite"
    fi
    if is_true_string "$add_modern_sources"; then
        apt_sources "$suite" "modern"
    fi
}

# Usage: write_sources "suite"
# Suite: old-stable, stable, testing, unstable
write_sources () {
    suite="$1"
    shift
    t_sources="/etc/apt/sources.list"
    if [ -f "$t_sources" ]; then
        mv "$t_sources" "${t_sources}.bak"
    fi
    if is_true_string "$add_traditional_sources"; then
        apt_sources "$suite" > "$t_sources"
    fi
    m_sources="/etc/apt/sources.list.d/${distro_type}.sources"
    if [ -f "$m_sources" ]; then
        mv "$m_sources" "${m_sources}.bak"
    fi
    if is_true_string "$add_modern_sources"; then
        apt_sources "$suite" "modern" > "$m_sources"
    fi
}

# Usage: set_sources "action" "suite"
# Action: show, write
# Suite: old-stable, stable, testing, unstable
set_sources () {
    action="$1"
    shift
    suite="$1"
    shift
    case "$action" in
        show)
            show_sources "$suite"
            ;;
        write)
            write_sources "$suite"
            ;;
    esac

}

# Usage: set_mirrors "suite"
# Suite: old-stable, stable, testing, unstable
set_mirrors () {
    suite="$1"
    debug="$2"
    if [ -z "$debug" ] && [ "$(id -u)" -ne 0 ]; then
        printf '%s\n' "running with regular user permissions, elevating permissions to super user"
        has_tty=""
        if tty | grep -qF -e "dev/tty" -e "dev/pts"; then
            has_tty=1
        fi
        if [ -n "$has_tty" ]; then
            exec sudo "$0" "$suite"
        else
            if [ -n "$SUDO_ASKPASS" ]; then
                exec sudo -A "$0" "$suite"
            else
                exec pkexec sudo "$0" "$suite"
            fi
        fi
    fi
    distro_info
    if [ -n "$debug" ]; then
        printf '%s\n' "the following settings will be applied:"
    fi
    if ! is_old_stable "$suite" && ! is_usrmerge_installed; then
        if [ -n "$debug" ]; then
            printf '%s\n' "apt: install usrmerge"
        else
            apt install usrmerge
        fi
    fi
    if [ -n "$debug" ]; then
        printf '%s\n\n' "apt sources: ${suite} suite"
        set_sources "show" "$suite"
    else
        set_sources "write" "$suite"
        apt update
    fi
}

main () {
    case ${1} in
        debug)
            if [ -n "${2}" ]; then
                case ${2} in
                    unstable|"${deb_unst}"|"${dev_unst}")
                        set_mirrors "unstable" "debug"
                        ;;
                    testing|"${deb_test}"|"${dev_test}")
                        set_mirrors "testing" "debug"
                        ;;
                    stable|"${deb_stab}"|"${dev_stab}")
                        set_mirrors "stable" "debug"
                        ;;
                    old-stable|"${deb_otab}"|"${dev_otab}")
                        set_mirrors "old-stable" "debug"
                        ;;
                    *)
                        printf '%s' "no valid suite chosen, choose from the current "
                        printf '%s\n' "old-stable, stable, testing or unstable suites!"
                        show_help
                        exit 1
                        ;;
                esac
            else
                echo "no suite chosen! choose a suite!"
                show_usage
                exit 1
            fi
            ;;
        unstable|"${deb_unst}"|"${dev_unst}")
            set_mirrors "unstable"
            ;;
        testing|"${deb_test}"|"${dev_test}")
            set_mirrors "testing"
            ;;
        stable|"${deb_stab}"|"${dev_stab}")
            set_mirrors "stable"
            ;;
        old-stable|"${deb_otab}"|"${dev_otab}")
            set_mirrors "old-stable"
            ;;
        -h|-help|--help|help)
            show_help
            ;;
        *)
            echo "no option chosen, choose debug or suite (old-stable, stable, testing, unstable)."
            echo "check the help section with either 'help' '-h' '--help' '-help'"
            show_usage
            exit 1
            ;;
    esac
}

init_user_mirrors () {
    mkdir -p "${usemirrors%/*}" || return 1
    cat << __HEREDOC__ > "$usemirrors"
# vim: ft=sh
# custom ${distro_type} mirror configuration
#
# Append additional mirror domains to the default list:
#   urls="\${urls} deb.devuan.org"
# Or overwrite the default list completely:
#   urls="deb.devuan.org"
urls="${urls}"

# Source list format to generate:
#   traditional - one-line /etc/apt/sources.list
#   modern      - DEB822 /etc/apt/sources.list.d/${distro_type}.sources
#   both        - generate both formats
sources_type="${sources_type}"
__HEREDOC__
}

configdir="${XDG_CONFIG_HOME:-$HOME/.config}"

UserID=$(id -u)
# this will usually be used with sudo so we have to load the correct file
if [ "$UserID" -eq 0 ]; then
    # prefer SUDO_USER, fall back to logname, then root
    user="${SUDO_USER:-$(logname 2>/dev/null)}"
    if [ -n "$user" ] && [ "$user" != "root" ]; then
        user_home=$(getent passwd "$user" | cut -d: -f6)
        configdir="${user_home:-/home/${user}}/.config"
    fi
fi

usemirrors="${configdir}/${distro_type}/mirrors"

if [ ! -f "$usemirrors" ] && [ "$UserID" -ne 0 ]; then
    init_user_mirrors
fi

if [ -f "$usemirrors" ]; then
    # yep, we do NOT check the contents just source them blindly
    # if the user wrote something bad it is his problem~~
    . "$usemirrors"
fi

case "$sources_type" in
    traditional)
        add_traditional_sources="true"
        ;;
    modern)
        add_modern_sources="true"
        ;;
    both)
        add_traditional_sources="true"
        add_modern_sources="true"
        ;;
    *)
        # fallback
        add_traditional_sources="true"
        ;;
esac

main "$@"
