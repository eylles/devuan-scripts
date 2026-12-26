.POSIX:

include config.mk

.PHONY: all bin install uninstall clean

all: bin

bin: gldl

build:
	mkdir build

gldl: build
	cp gldl.sh build/$@
	chmod 755 build/$@

install: all
	mkdir -p $(BIN_LOC)
	cp -vf build/gldl        $(BIN_LOC)/gldl

uninstall:
	rm -vf $(BIN_LOC)/gldl

clean:
	rm -vrf build
