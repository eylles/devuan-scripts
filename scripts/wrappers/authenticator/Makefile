.POSIX:

include config.mk

.PHONY: all bin install uninstall clean

all: bin

bin: cotp-wrap authenticator type-decoded-qr

build:
	mkdir build

cotp-wrap: build
	cp cotp-wrap.sh build/$@
	chmod 755 build/$@

authenticator: build
	cp authenticator.sh build/$@
	chmod 755 build/$@

type-decoded-qr: build
	cp type-decoded-qr.sh build/$@
	chmod 755 build/$@

install: all
	mkdir -p $(BIN_LOC)
	cp -vf build/cotp-wrap        $(BIN_LOC)/cotp-wrap
	cp -vf build/authenticator    $(BIN_LOC)/authenticator
	cp -vf build/type-decoded-qr  $(BIN_LOC)/type-decoded-qr

uninstall:
	rm -vf $(BIN_LOC)/cotp-wrap
	rm -vf $(BIN_LOC)/authenticator
	rm -vf $(BIN_LOC)/type-decoded-qr

clean:
	rm -vrf build
