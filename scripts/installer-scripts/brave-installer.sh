#!/bin/sh

myname="${0##*/}"

architecture=$(uname -m)

keyring_name="brave-browser-archive-keyring.gpg"
keyring_dir="/usr/share/keyrings"
keyring_path="${keyring_dir}/${keyring_name}"
keyring_url="https://brave-browser-apt-release.s3.brave.com"


fetch_keyring (){
    curl -fsSLo \
        "$keyring_path" \
        "${keyring_url}/${keyring_name}"
}

add_sources () {
    # if you are on an x86_64 system it is likely you will add the i386 arch
    # to your system in order to install steam and wine
    # with this that message about Skipping acquire of 'main/binary-i386/Packages'
    # will not appear from the breave repo
    if [ "$architecture" = "x86_64" ]; then
        m_arch="arch=amd64"
    else
        m_arch=""
    fi
    signer="signed-by=${keyring_path}"
    url="https://brave-browser-apt-release.s3.brave.com/"
    suite="stable main"
    debsrc="deb [ ${m_arch} ${signer} ] ${url} ${suite}"
    echo "$debsrc" \
        | tee /etc/apt/sources.list.d/brave-browser-release.list
}

install_brave () {
    apt update
    apt install brave-browser -y
}

main () {
    echo "${myname}: acquiring brave keyring"
    fetch_keyring
    echo "${myname}: adding sources list to '/etc/apt/sources.list.d/brave-browser-release.list'"
    add_sources
    echo "${myname}: installing brave"
    install_brave
}


case "$1" in
    run)
        main
    ;;
    install)
        if [ "$( id -u )" -eq 0 ]; then
            main
        else
            has_tty=""
            if tty | grep -qF -e "dev/tty" -e "dev/pts"; then
                has_tty=1
            fi
            if [ -n "$has_tty" ]; then
                sudo "$0" "run"
            else
                if [ -n "$SUDO_ASKPASS" ]; then
                    sudo -A "$0" "run"
                else
                    pkexec sudo "$0" "run"
                fi
            fi
        fi
    ;;
esac
