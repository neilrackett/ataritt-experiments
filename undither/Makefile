# Builds UNDITHER.TTP, which runs an ST low res program on a TT in TT low
# res with its dithering turned into colours.
#
#   make          build dist/UNDITHER.TTP
#   make tt       build, then run the Flood demo with it in Hatari as a TT
#   make clean    remove dist/ and build/
#
# Needs stcmd (atarist-toolkit-docker) for vasm. make tt needs Hatari, a
# TT's TOS 3.06 (TOS), and mtools to take the Flood demo off the disk in
# disk/, which isn't included.
#
#   make tt PROGRAM=TITLE.PI1        a picture from pictures/
#   make tt PROGRAM=                 UNDITHER.TTP alone: it stays in memory
#   make tt OPTIONS=-2               with options
#   make tt HATARI=~/hatari-build/src/hatari
#
# TOS 3.06 waits for hard disks as it starts: press a key to skip that.

SRC     := src/undither.s src/machine.s src/convert.s
DISK    := disk/STACTN27.ST
HD      := build/hd
PROGRAM := FLOODEMO.TOS
# -c: the demo's sampled sound changes its own code as it plays, and with
# the 68030's caches on the game waits for ever for it to finish
OPTIONS := -c

# stcmd mounts the working folder at /tmp in the container
VASM := STCMD_NO_TTY=1 STCMD_QUIET=1 ST_WORKING_FOLDER="$(CURDIR)" \
        stcmd vasmm68k_mot -quiet -I/tmp/src

HATARI = /Applications/Hatari.app/Contents/MacOS/hatari
TOS = $(HOME)/Library/CloudStorage/Dropbox/Atari ST/TOS Images/TOS 3.06 - UK.rom
HATARI_FLAGS =

.PHONY: all hd tt clean

all: dist/UNDITHER.TTP

# -tos-flags=7: load into TT RAM and take memory from it, where there is
# some. An ST program can't reach us there.
dist/UNDITHER.TTP: $(SRC)
	mkdir -p dist build
	$(VASM) -Ftos -tos-flags=7 -nosym -m68030 -L /tmp/build/undither.lst \
	    -o /tmp/$@ /tmp/src/undither.s

# A hard disk for Hatari: UNDITHER.TTP, the Flood demo from the disk, any
# pictures in pictures/, and GO.TOS, which starts UNDITHER.TTP with the
# command line in GO.INF. Hatari can't give a program one itself.
build/go.TOS: tools/go.s
	mkdir -p build
	$(VASM) -Ftos -nosym -m68000 -o /tmp/$@ /tmp/$<

$(HD)/FLOODEMO.TOS: $(DISK)
	mkdir -p $(HD)
	mcopy -n -i $(DISK) ::FLOODEMO.TOS $@
	touch $@

# The demo is needed when it's what is run, and copied whenever the disk
# is there
hd: dist/UNDITHER.TTP build/go.TOS \
    $(if $(or $(wildcard $(DISK)),$(filter FLOODEMO.TOS,$(PROGRAM))),$(HD)/FLOODEMO.TOS)
	mkdir -p $(HD)
	cp dist/UNDITHER.TTP $(wildcard pictures/*.PI1) $(HD)
	cp build/go.TOS $(HD)/GO.TOS
	printf 'UNDITHER.TTP $(OPTIONS) $(PROGRAM)\r\n' > $(HD)/GO.INF

tt: hd
	"$(HATARI)" --machine tt --tos "$(TOS)" --memsize 2 --ttram 4 \
	    --addr24 off --mmu on --fpu 68882 --monitor vga --tos-res low \
	    --harddrive "$(CURDIR)/$(HD)" --gemdos-drive C \
	    --auto 'C:\GO.TOS' $(HATARI_FLAGS)

clean:
	rm -rf dist build
