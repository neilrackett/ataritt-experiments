# Atari TT undither

<table>
<tr>
<td><img src="docs/title.png" width="400" /></td>
<td><img src="docs/title-undithered.png" width="400" /></td>
</tr>
<tr>
<td><img src="docs/detail.png" width="400" /></td>
<td><img src="docs/detail-undithered.png" width="400" /></td>
</tr>
<tr>
<td><img src="docs/doom.png" width="400" /></td>
<td><img src="docs/doom-undithered.png" width="400" /></td>
</tr>
<tr>
<td><img src="docs/doom-detail.png" width="400" /></td>
<td><img src="docs/doom-detail-undithered.png" width="400" /></td>
</tr>
</table>

ST low res programs on an Atari TT, in TT low res, with their dithering
turned into colours, by [Neil Rackett](https://neilrackett.com/atarist).

## Introduction

An ST low res screen has 16 colours, and the pictures drawn for it get more
by dithering: two colours in a chequerboard, for the one between them. A TT
has 256 colours in TT low res. `UNDITHER.TTP` runs an ST low res program
there and shows every chequerboard it finds as the colour it stands for, as
the program draws:

- the program is not changed, and does not know: it sets the screen, the
  resolution and its 16 colours as it would on an ST
- each of its 200 rows is shown on two of the TT's 480 lines, 400 in all,
  in the middle of the screen
- the title screen of the Flood demo above goes from 16 colours to 48, and
  to 70 with `-q`, which finds one pixel in four of a second colour as well
- [STDOOM](https://github.com/indyjo/STDOOM), which dithers DOOM's 256
  colours down to the ST's 16, goes from 14 colours to 56 with `-q`
- it can also show a Degas or NEOchrome picture, or stay in memory and do
  the same for anything that sets ST low, the desktop included

## Running

```
UNDITHER.TTP [-1|-2|-3] [-q] [-fN] [-c] program [its command line]
```

| Command line            | Description                                           |
| ----------------------- | ----------------------------------------------------- |
| `UNDITHER.TTP GAME.PRG` | Runs the program                                      |
| `UNDITHER.TTP PIC.PI1`  | Shows a `.PI1` or `.NEO` picture until a key is pressed |
| `UNDITHER.TTP`          | Stays in memory until the TT is reset                 |

| Option           | Description                                                     |
| ---------------- | --------------------------------------------------------------- |
| `-1`, `-2`, `-3` | How wide a chequerboard must be to count: one, two or three steps of it side by side. `-1` if not given: it finds the most, and softens some diagonal lines with it. `-2` and `-3` leave those lines alone, and find less |
| `-q`             | Find the other common dither too: one pixel in four of a second colour, which is most of what a program makes that dithers a picture down to 16 colours. Those come out flat, and chequerboards then come out at half their contrast, not flat: there is room in 256 colours for one or the other. It is slower, and takes 80K more memory |
| `-fN`            | Redraw at most N of the 200 rows a frame: 100 if not given. Fewer leaves more of the 68030 for the program, more keeps up with a screen that is all changing |
| `-c`             | Run the program with the 68030's caches off, for one that changes its own code as it runs |

The program can be started from any resolution. One that uses GEM should be
started from an ST low desktop, as on any TT. Left in memory, from the
desktop or the `AUTO` folder, `UNDITHER.TTP` does nothing in the TT's other
resolutions.

The Flood demo from ST Action's disk 27 needs nothing changed, but it does
need `-c`: copy `FLOODEMO.TOS` from the disk and run
`UNDITHER.TTP -c FLOODEMO.TOS`. The demo's sampled sound changes its own
code as it plays, which the 68030's caches don't notice, and with them on
the game waits for ever for the sound to finish, on any TT, with
`UNDITHER.TTP` or without. The joystick's button starts it, on the title
screen and again on the credits.

STDOOM is the experiment `-q` was made for: `UNDITHER.TTP -q STDOOM.TOS`,
with `DOOM1.WAD` beside it. Started in ST low, as `UNDITHER.TTP` starts it,
STDOOM draws 16 colours with one pixel in four or two in four of a second
colour for the shades between, and most of that comes out flat. It is
slower for it: in Hatari, STDOOM's third demo plays at 26 frames a second
on a TT in ST low by itself, 17 with `UNDITHER.TTP`, and 11 with `-q`.

## System requirements

- An Atari TT with a colour monitor
- 150K of ST RAM free, above what the program needs
- TT RAM, for preference: `UNDITHER.TTP` loads there, where an ST program
  can't write over it. Without it, it takes 135K more of ST RAM, or 215K
  with `-q`. A program that loads into TT RAM itself has that much less
  of it

Tested in Hatari as a TT (TOS 3.06) with 2MB of ST RAM and 4MB of TT RAM,
the Flood demo's first level included, but not yet on a real TT. What
Hatari can't say about a real one was looked up in Motorola's and Atari's
manuals and the TOS 3.06 ROM. Hatari must have its MMU emulation turned on
(`--mmu on`): `UNDITHER.TTP` says so and leaves if it isn't.

What it doesn't do:

- make a program run on a TT. One that doesn't without it won't with it:
  of the three on the ST Action disk, Thunderstrike and Rotox don't
- more than one set of colours a frame. A program that changes its colours
  part of the way down the screen is shown with the ones it has when its
  own VBL routine ends, all the way down
- dithers other than two colours half and half, or with `-q` three parts
  to one: no stripes, and nothing of three colours
- anything for a program that never lets a VBL interrupt happen, one that
  uses the MMU itself, or one that reads where on the screen the TT has
  got to (`$FF8209`), which doesn't move
- keep the caches off once it is left in memory with `-c`: the desktop
  turns them back on for the next program

As Hatari times a TT, a whole screen takes about 14ms to redraw with no
dithering and about 25ms dithered all over, where a frame is 17ms. Rows
that haven't changed aren't redrawn, so a still picture costs the program
under 1% of the 68030, and a screen that is all changing is shown 30 times
a second and takes about half of it. With `-q` a whole screen of dithering
takes about 75ms.

## Building

| Command      | Description                                                       |
| ------------ | ----------------------------------------------------------------- |
| `make`       | Builds `dist/UNDITHER.TTP`                                        |
| `make tt`    | Builds, then runs the Flood demo with it in Hatari as a TT        |
| `make clean` | Removes `dist/` and `build/`                                      |

Building needs `stcmd` from
[atarist-toolkit-docker](https://github.com/sidecartridge/atarist-toolkit-docker)
for vasm. `make tt` needs Hatari, a TT's TOS 3.06 and mtools. Hatari is
taken from `/Applications`, and TOS from where the `Makefile` says.

ST Action's disk with the Flood demo, and the screens of Flood and STDOOM
the pictures above were made from, aren't ours to give away, so they
aren't included. For `make tt`, put the disk in `disk/STACTN27.ST`, and
any `.PI1` pictures to show in `pictures/`:

```sh
make tt PROGRAM=TITLE.PI1        # pictures/TITLE.PI1
make tt PROGRAM=                 # UNDITHER.TTP alone, staying in memory
make tt OPTIONS="-c -2"          # -c alone if not given, for the demo
make tt HATARI=~/hatari-build/src/hatari TOS=~/tos306uk.img
```

## How it works

The TT's screen in TT low res has eight planes where the ST's has four. The
low four are the ST's own, and the high four are zero, except where a pixel
is dithered: there they are its colour XORed with the other colour of the
dither. So colours 0 to 15 are the ST's 16, in the same order, and colour
`(a XOR b) * 16 + a` is `a` and `b` mixed. Any two of 16 colours have a
place among the 256. The mix is not the level halfway between the two: a
chequerboard gives the eye half of each colour's light, and a monitor's
light is not in proportion to the level, so the mix is as bright as the two
look together, which is nearer the brighter one (for a gamma of 2.2).

Dithering is looked for in two rows at a time, 32 pixels at once, a plane
at a time with no pixel ever unpacked. A cell is a pixel and the one to its
right, over the two below them, where each is the colour of the one
diagonally below it and not of the one straight below: two colours in a
chequerboard. A cell (or two or three side by side, with `-2` or `-3`) is
dithering, and all its pixels are marked. A marked pixel's other colour is the one below
it, or above it for the lower row.

With `-q`, one pixel in four of a second colour is looked for in the same
two rows: a row of one colour over or under a row with the second colour at
every other pixel. Four pixels of that are a window, and all eight pixels of
a window are marked, where no chequerboard has marked them already. There
are only two places among the 256 for each pair of colours, and three mixes
to show: three parts to one, half and half, and one part to three. So with
`-q` colour `(a XOR b) * 16 + a` is three parts `a` to one part `b`. Every
pixel of a window is shown with the first colour's planes, the odd ones
too, and the window comes out flat. A chequerboard comes out as a
chequerboard of the two uneven mixes, at half the contrast it had.

The program has to believe it is on an ST, and that takes three things:

- The 68030's MMU puts a page of RAM where the video registers are. TOS
  already runs a TT with the MMU on, so this is its tree again with smaller
  pages and one of them changed. What the program, or TOS for it, writes to
  the screen's address, the resolution and the 16 colours is kept there and
  not obeyed. The real registers are still there for `UNDITHER.TTP`, at
  another address.
- The 68030's VBR moves the vectors to a table where every one jumps
  through the vector at the usual address, except the VBL. A program can
  take every vector for itself and `UNDITHER.TTP` still runs each frame,
  after the program's own VBL routine and with interrupts as that left
  them, so it is not kept waiting.
- Each frame, the registers the program wrote are read. In ST low the TT
  is put in TT low showing a screen of `UNDITHER.TTP`'s own, with 256
  colours made from the program's 16. Any other resolution is passed on to
  the real registers.

The MMU also says which rows to look at: the 68030 sets a bit for each 1K
of memory that is written to. Rows of the program's screen in a page that
has been written to are compared with a copy, the ones that differ are
looked at again for dithering with the rows above and below them, and those
are redrawn. One whole picture is finished before the next is started, so
the screen never shows part of one and part of the next. A disk can put a
picture in memory with no instruction writing it, which the MMU knows
nothing of, so eight rows are compared each frame whatever it says, all 200
in under half a second.

The details are in `src/machine.s` and `src/convert.s`.

## Files

- `src/undither.s` - the command line, the picture, and running the program
- `src/machine.s` - the MMU, the vectors and the video registers
- `src/convert.s` - the program's screen, drawn on the TT's
- `tools/go.s` - `GO.TOS`, which gives a program a command line in Hatari
- `docs/` - the pictures above

## What's next?

- More than one set of colours a frame, for games that change theirs part
  of the way down the screen with Timer B. On a real TT, Timer B counts TT
  low's 480 lines, so those games' changes come in the wrong place as well
  as being missed. `UNDITHER.TTP` could move each one to the TT line that
  matches and build the 256 colours again there, or find such a game and
  leave it in ST low, undithered

## Licence

Licensed under the GNU GPL v3 — see [LICENSE](LICENSE). Flood is by Bullfrog
Productions, published by Electronic Arts in 1990; the demo was given away
with ST Action. The frame of DOOM is from the shareware game, by id
Software, as [STDOOM](https://github.com/indyjo/STDOOM) draws it.
