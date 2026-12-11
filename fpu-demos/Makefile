# ataritt-experiments - the atarist-sfp004 demos, rebuilt for the Atari TT
# by Neil Rackett
#
# Sources are in src/, the built programs go in dist/.
#
#   make            build all the demos
#   make lores      dist/TORUS.TOS     raymarcher, 80x60 chunky blocks
#   make hires      dist/TORUSHI.TOS   raymarcher, 160x120 chunky blocks
#   make mandel     dist/MANDEL.TOS    endless shining Mandelbrot zoom
#   make mesh       KNOTMESH.TOS       polygon mesh
#   make cube       CUBEMESH.TOS       classic spinning cube (benchmark)
#   make jet        JETMESH.TOS        F-22 model from 3DOS
#   make ico        ICOSMESH.TOS       geodesic sphere from an icosahedron
#   make grey       dist/GREYSPHR.TOS  5,120-face sphere in 256 greys
#   make clean      remove dist/
#
# The four polygon demos are each built three ways, a folder for each:
#
#   make filled     dist/filled/       filled, in TT med (640x480)
#   make smearmed   dist/smearmed/     the TT shifter's smear mode, TT med
#   make smearlow   dist/smearlow/     smear mode in TT low (320x480)
#   make smear      both smear folders
#
# mesh, cube, jet and ico build just that demo, in all three. Build with
# `make TTLOW=1` to fill in TT low res instead (320x480, 256 colours, finer
# shading for coarser edges). `make clean` first: the binaries don't
# remember which they were.
#
# Build with the m68k-atari-mint cross toolchain on your PATH, or with
# atarist-toolkit-docker: `STCMD_NO_TTY=1 stcmd make`. The newer ELF
# toolchain works too: `make CC=m68k-atari-mintelf-gcc`.

SRC  := src
DIST := dist

CC    := m68k-atari-mint-gcc
FLAGS := $(CC:-gcc=-flags)

# The TT's 68882 sits on the 68030's coprocessor bus, so unlike the ST's
# memory-mapped SFP-004 it runs real FPU instructions: build for the 68030
# with the 68881 instruction set (which links the 68020-60 multilib) and let
# the compiler issue them. -fno-math-errno lets sqrtf() be one FSQRT.
CFLAGS := -m68030 -m68881 -O2 -fomit-frame-pointer -fno-math-errno -Wall

# Load into TT-RAM and Malloc from it where a TT has some: the 68030 runs
# 32-bit from it with no video contention. The screens are Mxalloc'ed from
# ST-RAM, the only RAM the shifter can see.
PRGFLAGS := --mfastram --mfastalloc

DEPS := $(SRC)/atari_tt.c $(SRC)/atari_tt.h

TTLOW ?= 0
POLY  := $(SRC)/poly.h $(SRC)/sintab.h $(DEPS)
SMEAR := $(SRC)/smear.h $(POLY)

# Compile and link a program from the .c files among its prerequisites,
# then mark it for TT-RAM.
define build
	$(CC) $(CFLAGS) $(1) -o $@ $(filter %.c,$^) $(2)
	$(FLAGS) -s $(PRGFLAGS) $@
endef

# The polygon demos' builds: filled, and smeared in TT med and TT low
FILLED := -O3 -DTTLOW=$(TTLOW)
SMRMED := -O3 -DSMEAR=1 -DTTLOW=0
SMRLOW := -O3 -DSMEAR=1 -DTTLOW=1
MESHES := KNOTMESH CUBEMESH JETMESH ICOSMESH
FOLDERS := filled smearmed smearlow

.PHONY: all lores hires mesh cube jet ico grey mandel $(FOLDERS) smear clean

all: lores hires mandel grey $(FOLDERS)

lores: $(DIST)/TORUS.TOS

hires: $(DIST)/TORUSHI.TOS

mandel: $(DIST)/MANDEL.TOS

mesh: $(FOLDERS:%=$(DIST)/%/KNOTMESH.TOS)

cube: $(FOLDERS:%=$(DIST)/%/CUBEMESH.TOS)

jet: $(FOLDERS:%=$(DIST)/%/JETMESH.TOS)

ico: $(FOLDERS:%=$(DIST)/%/ICOSMESH.TOS)

grey: $(DIST)/GREYSPHR.TOS

filled: $(MESHES:%=$(DIST)/filled/%.TOS)

smearmed: $(MESHES:%=$(DIST)/smearmed/%.TOS)

smearlow: $(MESHES:%=$(DIST)/smearlow/%.TOS)

smear: smearmed smearlow

$(DIST) $(FOLDERS:%=$(DIST)/%):
	mkdir -p $@

## Real-time SDF raymarcher in TT low res (256 colours): every pixel is
## sphere-traced signed-distance work on the 68882. Slow and glorious.
$(DIST)/TORUS.TOS: $(SRC)/torus.c $(SRC)/sintab.h $(DEPS) | $(DIST)
	$(call build)

$(DIST)/TORUSHI.TOS: $(SRC)/torus.c $(SRC)/sintab.h $(DEPS) | $(DIST)
	$(call build,-DHIRES=1)

## Faceted mesh in TT medium res: the 68882 does vertex transform and
## projection, the 68030 integer cull/sort/span-fill. Built for frame rate.
## In smear mode (smear.h) the faces are drawn front to back, with a pixel
## where each visible span starts instead of a fill.
$(DIST)/filled/KNOTMESH.TOS: $(SRC)/knotmesh.c $(POLY) | $(DIST)/filled
	$(call build,$(FILLED))

$(DIST)/smearmed/KNOTMESH.TOS: $(SRC)/knotmesh.c $(SMEAR) | $(DIST)/smearmed
	$(call build,$(SMRMED))

$(DIST)/smearlow/KNOTMESH.TOS: $(SRC)/knotmesh.c $(SMEAR) | $(DIST)/smearlow
	$(call build,$(SMRLOW))

## The traditional spinning cube: minimum geometry, same pipeline.
$(DIST)/filled/CUBEMESH.TOS: $(SRC)/cubemesh.c $(POLY) | $(DIST)/filled
	$(call build,$(FILLED))

$(DIST)/smearmed/CUBEMESH.TOS: $(SRC)/cubemesh.c $(SMEAR) | $(DIST)/smearmed
	$(call build,$(SMRMED))

$(DIST)/smearlow/CUBEMESH.TOS: $(SRC)/cubemesh.c $(SMEAR) | $(DIST)/smearlow
	$(call build,$(SMRLOW))

## The low-poly F-22 from 3DOS (model data in f22.h): the mesh pipeline
## with four materials and a 200-triangle painter's sort.
$(DIST)/filled/JETMESH.TOS: $(SRC)/jetmesh.c $(SRC)/f22.h $(POLY) \
                            | $(DIST)/filled
	$(call build,$(FILLED))

$(DIST)/smearmed/JETMESH.TOS: $(SRC)/jetmesh.c $(SRC)/f22.h $(SMEAR) \
                              | $(DIST)/smearmed
	$(call build,$(SMRMED))

$(DIST)/smearlow/JETMESH.TOS: $(SRC)/jetmesh.c $(SRC)/f22.h $(SMEAR) \
                              | $(DIST)/smearlow
	$(call build,$(SMRLOW))

## A geodesic sphere: an icosahedron with each face split into four, twice
## over, and convex like the cube, so it needs no depth sort either.
$(DIST)/filled/ICOSMESH.TOS: $(SRC)/icosmesh.c $(POLY) | $(DIST)/filled
	$(call build,$(FILLED))

$(DIST)/smearmed/ICOSMESH.TOS: $(SRC)/icosmesh.c $(SMEAR) | $(DIST)/smearmed
	$(call build,$(SMRMED))

$(DIST)/smearlow/ICOSMESH.TOS: $(SRC)/icosmesh.c $(SMEAR) | $(DIST)/smearlow
	$(call build,$(SMRLOW))

## The same sphere split twice more, 5,120 faces, in the TT shifter's grey
## mode: TT low's 256 colours as 256 greys. Smear mode, drawn in TT-RAM.
$(DIST)/GREYSPHR.TOS: $(SRC)/icosmesh.c $(SMEAR) | $(DIST)
	$(call build,-O3 -DGREY=1)

## Endless Mandelbrot zoom in TT low res: the 68882 iterates in its 80-bit
## registers and branches on its own compare; a VBL shines 208 colours.
$(DIST)/MANDEL.TOS: $(SRC)/mandel.c $(DEPS) | $(DIST)
	$(call build,-O3,-lm)

clean:
	rm -rf $(DIST)
