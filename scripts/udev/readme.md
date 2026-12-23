# udev

# ddcci hotplug

An udev rule along a helper script, the udev rule is set to react to changes in DRM devices
(/sys/class/drm), upon a change it runs the helper script, the script loads the ddcci and
ddcci_backlight kernel modules then proceeds to register the display device so that the
`/sys/class/backlight/ddcciN` (where N is the display's bus number) subdir can be populated.

The script keeps a rundir at `/run/ddcci-devices`, there it keeps markers for the connected displays
in the form of empty `N.ddcci` files, additionally a log of the hotplug calls handled by the script
is kept at `/run/ddcci-devices/hotplug.log`

The script can be installed with the provided makefile, just edit config.mk as needed before
running `make install`.
