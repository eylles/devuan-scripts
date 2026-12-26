## rofi-askpass

A wrapper for using rofi as a SUDO_ASKPASS provider, just copy to somewhere in your path, ideally in
`/usr/local/bin` and set the SUDO_ASKPASS var, if you want to keep in with debian convention and
have something in the expected location then link the script to `/usr/bin/ssh-askpass` and just set
`SUDO_ASKPASS=/usr/bin/ssh-askpass` in your profile.
Configuration is a regular rofi config.rasi file located at:
`${XDG_CONFIG_HOME:-$HOME/.config}/rofi-askpass/config.rasi`

