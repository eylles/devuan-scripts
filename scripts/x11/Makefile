.POSIX:

PREFIX = /usr/local
BIN_LOC = $(PREFIX)/bin
LIB_LOC = $(PREFIX)/lib/displayd

include config.mk

.PHONY: all bin install uninstall clean

all: bin

bin: displayd.sh displayselect.sh


build:
	mkdir build

displayd.sh: build
	sed "s|displayselect.sh|displayselect|g" displayd.sh  > build/$@
	chmod 755 build/$@


displayselect.sh: build
	cp -f displayselect.sh build/$@
	chmod 755 build/$@

install: all
	mkdir -p $(DESTDIR)$(BIN_LOC)
	mkdir -p $(DESTDIR)$(LIB_LOC)
	cp -vf build/displayd.sh  $(DESTDIR)$(LIB_LOC)/displayd.sh
	cp -vf build/displayselect.sh  $(DESTDIR)$(LIB_LOC)/displayselect.sh
	ln -sf $(LIB_LOC)/displayd.sh  $(DESTDIR)$(BIN_LOC)/displayd
	ln -sf $(LIB_LOC)/displayselect.sh  $(DESTDIR)$(BIN_LOC)/displayselect

uninstall:
	rm -vf $(DESTDIR)$(BIN_LOC)/displayd
	rm -vf $(DESTDIR)$(BIN_LOC)/displayselect
	rm -vf $(DESTDIR)$(LIB_LOC)/displayd.sh
	rm -vf $(DESTDIR)$(LIB_LOC)/displayselect.sh

clean:
	rm -vrf build
