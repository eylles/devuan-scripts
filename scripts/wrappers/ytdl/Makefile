.POSIX:

include config.mk

.PHONY: all bin install uninstall clean

all: bin

bin: ytdl

build:
	mkdir build

ytdl: build
	cp ytdl.sh build/$@
	chmod 755 build/$@

install: all
	mkdir -p $(BIN_LOC)
	cp -vf build/ytdl        $(BIN_LOC)/ytdl

uninstall:
	rm -vf $(BIN_LOC)/ytdl

clean:
	rm -vrf build
