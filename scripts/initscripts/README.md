# initscripts

initscripts for usage with sysvinit

# machine-id

An initscript to implement machine-id management, it can provide a static or volatile machine id
according to configuration in `/etc/default/machine-id.rc`, it also provides the `/etc/machine-id`
file, when set to static it is a regular text file, when set to volatile the file is a link to
`/run/machine-id`.

The script leverages `dbus-uuidgen` when available, when not it fallbacks to a thin function that
uses chars streamed from `/dev/urandom` which may be optionally prepended with the first mac address
found in `/sys/class/net/*/address`
