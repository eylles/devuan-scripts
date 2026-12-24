.POSIX:

include config.mk

.PHONY: all bin install uninstall clean

all: bin

bin: servicectl

build:
	mkdir build

servicectl: build
	cp servicectl.sh build/$@
	chmod 755 build/$@

install: all
	mkdir -p $(BIN_LOC)
	cp -vf build/servicectl        $(BIN_LOC)/servicectl

uninstall:
	rm -vf $(BIN_LOC)/servicectl

clean:
	rm -vrf build
