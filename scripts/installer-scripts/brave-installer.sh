#!/bin/sh

myname="${0##*/}"

architecture=$(uname -m)

keyring_name="brave-browser-archive-keyring.gpg"
keyring_dir="/usr/share/keyrings"
keyring_path="${keyring_dir}/${keyring_name}"
keyring_url="https://brave-browser-apt-release.s3.brave.com"

repo_url="$keyring_url"

apt_sources_dir="/etc/apt/sources.list.d"
sources_file_traditional="${apt_sources_dir}/brave-browser-release.list"
sources_file_modern="${apt_sources_dir}/brave-browser-release.sources"

sources_type="traditional"
add_traditional_sources=""
add_modern_sources=""

fetch_keyring (){
    if [ ! -r "$keyring_path" ]; then
        echo "${myname}: acquiring brave keyring"
        curl -fsSLo \
            "$keyring_path" \
            "${keyring_url}/${keyring_name}"
    fi
}

printurl () {
    printf '%s' "deb"
    printf '%s' " [ "
    if [ -n "$1" ]; then
        printf '%s' "arch=${1} "
    fi
    printf '%s' "signed-by=${keyring_path}"
    printf '%s' " ] "
    printf '%s' "${repo_url}/ "
    printf '%s' "stable main"
    printf '\n'
}

printstanza () {
    printf '%s\n' "Types: deb"
    printf '%s\n' "URIs: ${repo_url}"
    printf '%s\n' "Suites: stable"
    printf '%s\n' "Components: main"
    if [ -n "$1" ]; then
        printf '%s\n' "Architectures: ${1}"
    fi
    printf '%s\n' "Signed-By: ${keyring_path}"
}

add_sources () {
    # machine architecture
    m_arch=""
    # if you are on an x86_64 system it is likely you will add the i386 arch
    # to your system in order to install steam and wine
    # with this that message about Skipping acquire of 'main/binary-i386/Packages'
    # will not appear from the brave repo
    case "$architecture" in
        "x86_64")
            m_arch="amd64"
            ;;
        "aarch64")
            m_arch="arm64"
            ;;
    esac
    case "$sources_type" in
        "traditional")
            add_traditional_sources=1
            ;;
        "modern")
            add_modern_sources=1
            ;;
        "both")
            add_traditional_sources=1
            add_modern_sources=1
            ;;
    esac
    if [ -n "$add_traditional_sources" ]; then
        echo "${myname}: adding sources list to '$sources_file_traditional'"
        printurl "$m_arch" > "$sources_file_traditional"
    fi
    if [ -n "$add_modern_sources" ]; then
        echo "${myname}: adding sources to '$sources_file_modern'"
        printstanza "$m_arch" > "$sources_file_modern"
    fi
    if [ -z "$add_traditional_sources" ] && [ -r "$sources_file_traditional" ]; then
        echo "${myname}: removing sources file '$sources_file_traditional'"
        rm "$sources_file_traditional"
    fi
    if [ -z "$add_modern_sources" ] && [ -r "$sources_file_modern" ]; then
        echo "${myname}: removing sources file '$sources_file_modern'"
        rm "$sources_file_modern"
    fi
}

is_brave_installed () {
    dpkg -l brave-browser | grep -q '^ii'
}

install_brave () {
    if ! is_brave_installed; then
        echo "${myname}: installing brave"
        apt update
        apt install brave-browser -y
    fi
}

main () {
    case "$1" in
        type|sources-type|--type|--sources-type|-t)
            if [ -n "$2" ]; then
                case "$2" in
                    "traditional"|"modern"|"both")
                        sources_type="$2"
                        ;;
                esac
            fi
            ;;
        "traditional"|"modern"|"both")
            sources_type="$1"
            ;;
    esac
    fetch_keyring
    add_sources
    install_brave
}


case "$1" in
    run)
        shift
        main "$@"
    ;;
    install)
        shift
        if [ "$( id -u )" -eq 0 ]; then
            main "$@"
        else
            has_tty=""
            if tty | grep -qF -e "dev/tty" -e "dev/pts"; then
                has_tty=1
            fi
            if [ -n "$has_tty" ]; then
                sudo "$0" "run" "$@"
            else
                if [ -n "$SUDO_ASKPASS" ]; then
                    sudo -A "$0" "run" "$@"
                else
                    pkexec sudo "$0" "run" "$@"
                fi
            fi
        fi
    ;;
esac
