.POSIX:

include config.mk

.PHONY: all bin install uninstall clean

all: bin

bin: rofi-askpass

build:
	mkdir build

rofi-askpass: build
	cp rofi-askpass.sh build/$@
	chmod 755 build/$@

install: all
	mkdir -p $(BIN_LOC)
	cp -vf build/rofi-askpass        $(BIN_LOC)/rofi-askpass

uninstall:
	rm -vf $(BIN_LOC)/rofi-askpass

clean:
	rm -vrf build
