.POSIX:

PREFIX = /etc
INITSCRIPT_LOC = $(PREFIX)/init.d
CONFIG_LOC = $(PREFIX)/default/

include config.mk

.PHONY: all install uninstall clean

all: bin conf

bin: build/machine-id

conf: build/machine-id.rc

build:
	mkdir -p build

build/machine-id: build
	cp -f machine-id.init $@
	chmod 755 $@


build/machine-id.rc: build
	cp -f machine-id.rc $@

install: all
	mkdir -p $(DESTDIR)$(INITSCRIPT_LOC)
	mkdir -p $(DESTDIR)$(CONFIG_LOC)
	cp -vf build/machine-id              $(DESTDIR)$(INITSCRIPT_LOC)/machine-id
	cp -vf build/machine-id.rc           $(DESTDIR)$(CONFIG_LOC)/machine-id.rc

uninstall:
	rm -vf $(DESTDIR)$(INITSCRIPT_LOC)/machine-id
	rm -vf $(DESTDIR)$(CONFIG_LOC)/machine-id.rc

clean:
	rm -vrf build
