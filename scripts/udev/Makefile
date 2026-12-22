.POSIX:

PREFIX = /usr/local
UDEV_LIB = $(PREFIX)/lib/udev
RULE_LOC = $(UDEV_LIB)/rules.d
HELPER_LOC = $(UDEV_LIB)

include config.mk

.PHONY: all bin rule install uninstall clean

all: bin rule

bin: ddcci-hotplug.sh

rule: 99-ddcci-hotplug.rules

build:
	mkdir -p build

ddcci-hotplug.sh: build
	cp -f ddcci-hotplug.sh build/$@
	chmod 755 build/$@


99-ddcci-hotplug.rules: build
	sed "s|/usr/local/sbin|$(HELPER_LOC)|g" 99-ddcci-hotplug.rules  > build/$@
	chmod 644 build/$@

install: all
	mkdir -p $(DESTDIR)$(UDEV_LIB)
	mkdir -p $(DESTDIR)$(RULE_LOC)
	mkdir -p $(DESTDIR)$(HELPER_LOC)
	cp -vf build/99-ddcci-hotplug.rules  $(DESTDIR)$(RULE_LOC)/99-ddcci-hotplug.rules
	cp -vf build/ddcci-hotplug.sh        $(DESTDIR)$(HELPER_LOC)/ddcci-hotplug.sh

uninstall:
	rm -vf $(DESTDIR)$(RULE_LOC)/99-ddcci-hotplug.rules
	rm -vf $(DESTDIR)$(HELPER_LOC)/ddcci-hotplug.sh
	rmdir -p --ignore-fail-on-non-empty $(DESTDIR)$(UDEV_LIB)

clean:
	rm -vrf build
