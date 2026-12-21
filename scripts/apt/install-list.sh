#!/bin/sh

#################################################################################
#### a configurable script to quickly install or reinstall lists of packages ####
#################################################################################

myname=${0##*/}

packages="
accountsservice
lm-sensors
fancontrol
acpi
acpitool
acpid
acpi-call-dkms
pipewire
pipewire-pulse
pipewire-jack
pipewire-alsa
pipewire-audio
wireplumber
pulsemixer
poppler-utils
nala
atool
xorg
xserver-xorg-video-amdgpu
xserver-xorg-video-ati
xserver-xorg-video-radeon
xserver-xorg-input-libinput
xserver-xorg-input-wacom
linux-image-amd64
linux-headers-amd64
"

graphics_drivers="
firmware-linux
firmware-linux-nonfree
firmware-amd-graphics
firmware-misc-nonfree
libglx-mesa0
libegl1
libegl-mesa0
libgl1-mesa-dri
libdrm-radeon1
libdrm-amdgpu1
libdrm-common
libdrm2
libgbm1
librocm-smi64-1
mesa-libgallium
libvulkan1
libx11-xcb1
libxatracker2
mesa-vulkan-drivers
mesa-vdpau-drivers
mesa-va-drivers
mesa-utils
"

networking="
network-manager
iw
ethtool
"

gaming="
wine
winetricks
gamemode
"

devuan_base="
elogind
eudev
seatd
sysvinit-utils
"

common_base="
ntpsec
lsb-release
netcat-openbsd
psmisc
powermgmt-base
"

other="
upower
pkexec
btrfs-progs
"

flatpak="
flatpak
malcontent
"

vifm="
trash-cli
dosfstools
ueberzug
vifm
fuse3
fuseiso
fuse-zip
pmount
imagemagick
ffmpegthumbnailer
"

zsh="
bash-completion
zsh
zsh-autosuggestions
zsh-syntax-highlighting
"

compression="
zstd
archivemount
7zip
bzip2
rar
unar
unrar
"

downloading="
curl
aria2
wget
megatools
yt-dlp
gallery-dl
"

min_setup="
gtk3-nocsd
gtk2-engines-murrine
reportbug-gtk
yad
qt5ct
qt6ct
qt-style-kvantum
gparted
arandr
brightnessctl
brightness-udev
libnotify-bin
inotify-tools
fonts-ibm-plex
fonts-noto
fonts-noto-color-emoji
papirus-icon-theme
mpv
mpv-mpris
playerctl
nsxiv
picom
rofi
mate-polkit
gnome-keyring
pulseaudio-utils
lightdm
slick-greeter
awesome
awesome-extra
gpick
copyq
copyq-plugins
flameshot
xinput
cotp
libsecret-tools
python3-secretstorage
seahorse
zbar-tools
xclip
xcape
xterm
xdotool
xsettingsd
xsecurelock
xss-lock
xsct
xdg-desktop-portal-gtk
python3-dbus
zathura
zathura-pdf-poppler
nm-connection-editor
unclutter
"

console_prod="
python3-pip
python3-venv
python3-build
build-essential
inxi
ffmpeg
neowofetch
fastfetch
neovim
tree-sitter-cli
mediainfo
python3-pynvim
calcurse
w3m
shellcheck
tmux
git
python3-libtmux
btop
fzf
highlight
jq
ncdu
boxes
toilet
figlet
"

office_basic="
libreoffice-gtk3
libreoffice-core
libreoffice-base
libreoffice-common
libreoffice-writer
libreoffice-math
libreoffice-calc
libreoffice-draw
libreoffice-impress
"

latex="
texlive-base
texlive-binaries
texlive-bibtex-extra
texlive-font-utils
texlive-lang-spanish
texlive-lang-english
texlive-pictures
texlive-science
texlive-extra-utils
"

printing="
cups
hplip
hplip-gui
simple-scan
printer-driver-hpcups
printer-driver-hpijs
printer-driver-postscript-hp
system-config-printer
"

# return type: string
get_header_comment () {
    sed -n '/^#### /p' "$0" | sed 's/^#### /\t/ ; s/ ####$//'
}

show_usage () {
    printf '%s\n'   "Usage:"
    printf '\t%s %s\n' \
        "${myname}" \
        "[-y|--yes] check | debug | help | install [LIST] | reinstall [LIST] | dry-run [LIST]"
}

# Usage: show_help
show_help () {
    printf '%s\n'   "${myname}"
    get_header_comment
    show_usage
    printf '%s\n'   "[OPTIONS]:"
    printf '\t%-18s\t%s\n' "-y, --yes" "- assume yes to apt prompts and run non-interactively"
    printf '%s\n'   "[LIST]:"
    printf '\t%s\n' "the list of programs to install/reinstall, you can pass the list 'all'"
    printf '\t%s\n' "to install the programs from all the lists or a specific list"
    printf '\t%s\n' "the following lists are available:"
    printf '\t\t%-18s\t%-18s\n' "####   Var   ####" "####   Arg   ####"
    printf '\t\t%-18s\t%-18s\n' "\$packages" "packages"
    printf '\t\t%-18s\t%-18s\n' "\$zsh" "zsh"
    printf '\t\t%-18s\t%-18s\n' "\$console_prod" "console-prod"
    printf '\t\t%-18s\t%-18s\n' "\$compression" "compression"
    printf '\t\t%-18s\t%-18s\n' "\$min_setup" "min-setup"
    printf '\t\t%-18s\t%-18s\n' "\$downloading" "downloading"
    printf '\t\t%-18s\t%-18s\n' "\$networking" "networking"
    printf '\t\t%-18s\t%-18s\n' "\$vifm" "vifm"
    printf '\t\t%-18s\t%-18s\n' "\$gaming" "gaming"
    printf '\t\t%-18s\t%-18s\n' "\$office_basic" "office-basic"
    printf '\t\t%-18s\t%-18s\n' "\$latex" "latex"
    printf '\t\t%-18s\t%-18s\n' "\$printing" "printing"
    printf '\t\t%-18s\t%-18s\n' "\$other" "other"
    printf '\t\t%-18s\t%-18s\n' "\$flatpak" "flatpak"
    printf '\t\t%-18s\t%-18s\n' "\$graphics_drivers" "graphics-drivers"
    printf '\t\t%-18s\t%-18s\n' "\$devuan_base" "devuan-base"
    printf '\t\t%-18s\t%-18s\n' "\$common_base" "common"
    printf '\t%s\n' "to modify the lists write a file to \$XDG_CONFIG_HOME/install-list/proglist"
    printf '\t%s\n' "and inside write the modified program lists in one of the following formats:"
    printf '\t%s\n' "to append to the default lists:"
    printf '\t\t%s\n' "packages=\"\${packages} emacs ffmpeg\""
    printf '\t%s\n' "to overwrite the default lists:"
    printf '\t\t%s\n' "packages=\"emacs ffmpeg\""
    printf '\t%s\n' "besides the modifiable lists there exists some special lists that can be"
    printf '\t%s\n' "passed as arguments:"
    printf '\t\t%-18s\t%s\n' "all" "- all the lists except latex"
    printf '\t\t%-18s\t%s\n' "devuan" "- all lists except latex, printing and flatpak"
    printf '\t\t%-18s\t%s\n' "debian" "- all lists except latex, printing, flatpak and devuan_base"
}

check_list () {
    list_name="$1"
    shift
    missing_found=0

    printf 'Checking %s:\n' "$list_name"
    for pkg in "$@"; do
        cand=$(apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ {print $2}')
        if [ -z "$cand" ] || [ "$cand" = "(none)" ]; then
            providers=$(apt-cache showpkg "$pkg" 2>/dev/null | awk '
                /^Reverse Provides:/ { flag=1; next }
                flag && NF { printf "%s ", $1 }
            ')
            if [ -n "$providers" ]; then
                printf '  [VIRTUAL] %s -> provided by: %s\n' "$pkg" "$providers"
            else
                printf '  [MISSING] %s\n' "$pkg"
            fi
            missing_found=1
        fi
    done

    if [ "$missing_found" -eq 0 ]; then
        printf '  OK\n'
    fi
    return "$missing_found"
}

run_apt () {
    action="$1"
    shift
    case "${1}" in
        --dry-run)
            action="${action} ${1}"
            shift
            ;;
    esac
    if [ -n "$auto_yes" ]; then
        DEBIAN_FRONTEND=noninteractive apt $action -y $@
    else
        apt $action $@
    fi
}

main () {
    auto_yes=""
    # Extract -y / --yes from any argument position while preserving positional order
    argc=$#
    i=0
    while [ "$i" -lt "$argc" ]; do
        arg="$1"
        shift
        case "$arg" in
            -y|--yes)
                auto_yes=1
                ;;
            *)
                set -- "$@" "$arg"
                ;;
        esac
        i=$((i + 1))
    done

    case ${1} in
        check)
            if ! command -v apt-cache >/dev/null 2>&1; then
                printf '%s\n' "Error: apt-cache not found." >&2
                exit 1
            fi
            status=0
            check_list "packages" $packages || status=1
            check_list "networking" $networking || status=1
            check_list "graphics_drivers" $graphics_drivers || status=1
            check_list "zsh" $zsh || status=1
            check_list "console_prod" $console_prod || status=1
            check_list "compression" $compression || status=1
            check_list "min_setup" $min_setup || status=1
            check_list "downloading" $downloading || status=1
            check_list "vifm" $vifm || status=1
            check_list "gaming" $gaming || status=1
            check_list "devuan_base" $devuan_base || status=1
            check_list "common_base" $common_base || status=1
            check_list "office_basic" $office_basic || status=1
            check_list "latex" $latex || status=1
            check_list "printing" $printing || status=1
            check_list "other" $other || status=1
            check_list "flatpak" $flatpak || status=1
            exit "$status"
            ;;
        debug)
            echo "the following packages are to be installed:"
            echo "general:"
            echo $packages
            echo "networking:"
            echo $networking
            echo "graphics drivers:"
            echo $graphics_drivers
            echo "zsh:"
            echo $zsh
            echo "console productivity:"
            echo $console_prod
            echo "compression:"
            echo $compression
            echo "minimal setup:"
            echo $min_setup
            echo "downloading:"
            echo $downloading
            echo "vifm:"
            echo $vifm
            echo "gaming:"
            echo $gaming
            echo "devuan:"
            echo $devuan_base
            echo "common:"
            echo $common_base
            echo "basic office suite (libreoffice):"
            echo $office_basic
            echo "latex:"
            echo $latex
            echo "printing and scanning support:"
            echo $printing
            echo "others:"
            echo $other
            echo "flatpak support:"
            echo $flatpak
            ;;
        install|reinstall|dry-run)
            if [ -z "$2" ]; then
                echo "no packages selected!!!!"
                echo "select from the following list:"
                echo "    packages"
                echo "    networking"
                echo "    zsh"
                echo "    console_prod"
                echo "    compression"
                echo "    min_setup"
                echo "    downloading"
                echo "    vifm"
                echo "    gaming"
                echo "    office_basic"
                echo "    latex"
                echo "    printing"
                echo "    other"
                echo "    flatpak"
                echo "    graphics_drivers"
                echo "    devuan_base"
                exit 1
            fi
            case ${1} in
                dry-run)
                    apt_act="install --dry-run"
                    ;;
                *)
                    apt_act="$1"
                    if [ "$( id -u )" -ne 0 ]; then
                        echo "running with regular user permissions, elevating permissions to super user"
                        has_tty=""
                        if tty | grep -qF -e "dev/tty" -e "dev/pts"; then
                            has_tty=1
                        fi
                        if [ -n "$has_tty" ]; then
                            if [ -n "$auto_yes" ]; then
                                exec sudo "$0" -y "$@"
                            else
                                exec sudo "$0" "$@"
                            fi
                        else
                            if [ -n "$SUDO_ASKPASS" ]; then
                                if [ -n "$auto_yes" ]; then
                                    exec sudo -A "$0" -y "$@"
                                else
                                    exec sudo -A "$0" "$@"
                                fi
                            else
                                if [ -n "$auto_yes" ]; then
                                    exec pkexec sudo "$0" -y "$@"
                                else
                                    exec pkexec sudo "$0" "$@"
                                fi
                            fi
                        fi
                    fi
                    ;;
            esac
            case $2 in
                all)
                    tosintall="
                    $packages
                    $networking
                    $zsh
                    $console_prod
                    $compression
                    $min_setup
                    $downloading
                    $vifm
                    $gaming
                    $office_basic
                    $printing
                    $other
                    $flatpak
                    $graphics_drivers
                    $common_base
                    $devuan_base
                    "
                    run_apt $apt_act $tosintall
                    ;;
                debian|ubuntu|nodevuan)
                    tosintall="
                    $packages
                    $networking
                    $zsh
                    $console_prod
                    $compression
                    $min_setup
                    $downloading
                    $vifm
                    $other
                    $graphics_drivers
                    $common_base
                    "
                    run_apt $apt_act $tosintall
                    ;;
                devuan-base|devuan_base)
                    tosintall="
                    $devuan_base
                    $common_base
                    "
                    run_apt $apt_act $tosintall
                    ;;
                nodebian|devuan)
                    tosintall="
                    $packages
                    $networking
                    $zsh
                    $console_prod
                    $compression
                    $min_setup
                    $downloading
                    $vifm
                    $other
                    $graphics_drivers
                    $devuan_base
                    $common_base
                    "
                    run_apt $apt_act $tosintall
                    ;;
                general|packages)
                    run_apt $apt_act $packages
                    ;;
                networking)
                    run_apt $apt_act $networking
                    ;;
                common)
                    run_apt $apt_act $common_base
                    ;;
                zsh)
                    run_apt $apt_act $zsh
                    ;;
                console|console-prod|console_prod)
                    run_apt $apt_act $console_prod
                    ;;
                compression|comp|zip|rar)
                    run_apt $apt_act $compression
                    ;;
                min-setup|min_setup)
                    run_apt $apt_act $min_setup
                    ;;
                downloading|curl|megatools|download|dld)
                    run_apt $apt_act $downloading
                    ;;
                vifm)
                    run_apt $apt_act $vifm
                    ;;
                gaming)
                    run_apt $apt_act $gaming
                    ;;
                latex)
                    run_apt $apt_act $latex
                    ;;
                office-basic|office_basic)
                    run_apt $apt_act $office_basic
                    ;;
                printing|scanning|printer|hplip)
                    run_apt $apt_act $printing
                    ;;
                other)
                    run_apt $apt_act $other
                    ;;
                flatpak)
                    run_apt $apt_act $flatpak
                    ;;
                drivers|graphics|graphics-drivers|graphics_drivers)
                    run_apt $apt_act $graphics_drivers
                    ;;
                *)
                    echo "unknown package list $2"
                    show_help
                    exit 1
                    ;;
            esac
            ;;
        -h|--help|help)
            show_help
            ;;
        *)
            echo "no option chosen, use check, debug, install, reinstall or dry-run."
            show_usage
            exit 1
            ;;
    esac
}

init_user_lists () {
    mkdir -p "${uselists%/*}" || return 1
    cat << __HEREDOC__ > "$uselists"
# vim: ft=sh
# installable program lists
# you can overwrite these default lists by simply changing the listed packages
# or simply append to the default lists by writing them with just the additional
# packages preceded by the list set to itself in the manner of list="\${list} package"
# like this:
# gaming="
# \${gaming}
# lutris
# "

# general packages
packages="${packages}"

# graphics drivers and firmware
graphics_drivers="${graphics_drivers}"

# networking utilities
networking="${networking}"

# gaming packages
gaming="${gaming}"

# devuan base packages
devuan_base="${devuan_base}"

# common packages for all installs shared by debian and devuan
common_base="${common_base}"

# other system utilities
other="${other}"

# flatpak support
flatpak="${flatpak}"

# vifm file manager and preview tools
vifm="${vifm}"

# zsh shell and plugins
zsh="${zsh}"

# archive and compression tools
compression="${compression}"

# downloading utilities
downloading="${downloading}"

# minimal desktop and window manager setup
min_setup="${min_setup}"

# console productivity and development tools
console_prod="${console_prod}"

# basic office suite (libreoffice)
office_basic="${office_basic}"

# latex typesetting packages
latex="${latex}"

# printing and scanning support
printing="${printing}"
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

uselists="${configdir}/install-list/proglist"

if [ ! -f "$uselists" ] && [ "$UserID" -ne 0 ]; then
    init_user_lists
fi

if [ -f "$uselists" ]; then
    # yep, we do NOT check the contents just source them blindly
    # if the user wrote something bad it is his problem~~
    . "$uselists"
fi

main "$@"
