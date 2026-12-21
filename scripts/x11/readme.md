# x11

Scripts for usage in x11


# displayselect

Heavily modified off luke smith's script of the same name, it is used to select the display to use
and set display arrangements in multi display setups, it will nicely handle laptop setups where
external displays are connected.

# displayd

Small daemon to setup displays on laptops when an external display is connected, it leverages
displayselect, when the laptop lid is open and a display is connected the daemon will set up dual
display mode, when the laptop lid is closed and an external display is connected it will set single
display mode with the external display, when no external display is connected it will enforce the
internal display with single display mode.


Both scripts can be installed with the provided makefile, just edit config.mk as needed before
running `make install`.

Provided is a service file for usage with [shed](github.com/eylles/shed)
