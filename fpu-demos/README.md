# Atari TT FPU demos

<table>
<tr>
<td colspan="6" align="center">
<img src="docs/mandel.png" width="640" />
</td>
</tr>
<tr>
<td><img src="docs/torus.png" width="120" /></td>
<td><img src="docs/cubemesh.png" width="120" /></td>
<td><img src="docs/knotmesh.png" width="120" /></td>
<td><img src="docs/jetmesh.png" width="120" /></td>
<td><img src="docs/icosmesh.png" width="120" /></td>
<td><img src="docs/greysphr.png" width="120" /></td>
</tr>
</table>

The demos from [atarist-sfp004](https://github.com/neilrackett/atarist-sfp004),
rebuilt for the Atari TT030 by [Neil Rackett](https://x.com/neilrackett), and
a geodesic sphere new to the TT, also in 256 greys.

## Introduction

An ST can only reach a 68882 through the SFP-004 interface, which maps the
FPU's coprocessor registers into memory and drives every operation by hand.
The TT's 68030 talks to its 68882 directly, so these demos are plain C built
with `-m68030 -m68881`, and the compiler does the rest: FSGLMUL, FSQRT, FCMP
and friends, with the working values kept in FP0–FP7.

They also make use of the rest of the TT:

- TT medium (640×480, 16 colours) for the polygon demos, and TT low
  (320×480, 256 colours) for the raymarcher and the Mandelbrot
- The TT shifter's grey mode, TT low with 256 greys, for the grey sphere
- Code in TT-RAM where there is some, with the screens in ST-RAM
- 68030 caches on
- No blitter, so the 68030 clears only what was drawn

| Demo       | Binary                      | Mode   | Speed (TT)¹       | Speed (Mega STE)² |
| ---------- | --------------------------- | ------ | ----------------- | ----------------- |
| Raymarcher | `TORUS.TOS` / `TORUSHI.TOS` | TT low | ~5 fps / ~1.3 fps | Seconds per frame |
| Cube       | `filled/CUBEMESH.TOS`       | TT med | 60 fps            | ~50 fps           |
| Mesh       | `filled/KNOTMESH.TOS`       | TT med | ~15 fps           | ~6 fps            |
| Jet        | `filled/JETMESH.TOS`        | TT med | ~20 fps           | ~10 fps           |
| Sphere     | `filled/ICOSMESH.TOS`       | TT med | ~15 fps³          | –                 |
| Grey       | `GREYSPHR.TOS`              | TT low | ~5 fps⁴           | –                 |
| Mandelbrot | `MANDEL.TOS`                | TT low | 5–8 s a frame     | 10–50 s a frame   |

¹ TT with TOS 3.06.
² From atarist-sfp004: 320×200 in ST low, on a 16 MHz Mega STE with a 68882
(the Mandelbrot in Hatari).
³ In Hatari, and 30 fps in `smearmed`: not yet timed on a real TT.
⁴ In Hatari: not yet run on a real TT.

## Demos

### Raymarcher

A rotating (2,3) trefoil torus knot, sphere traced in real time: every pixel
is signed-distance work on the 68882, shaded in 64 colours. `TORUS.TOS`
renders 80×60 blocks, `TORUSHI.TOS` 160×120.

- The distance function needs only multiplies, divides and square roots, a
  single FPU instruction each
- Rays that miss a bounding sphere are skipped, and a cheap torus shell does
  most of the marching before the knot itself is tested
- Each pixel starts from last frame's distance, and alternate pixels are
  drawn on alternate frames
- TT low's pixels are twice as wide as they are tall, so the blocks are 4×8
  (2×4 in `TORUSHI.TOS`) to come out square

### Mesh, cube, jet and sphere

The same knot as a 26×6-segment faceted mesh, the traditional spinning cube
(so little geometry that it makes a good benchmark), the 200-triangle F-22
from xms0g's [3DOS](https://github.com/xms0g/3Dos), with four materials each
shaded on its own ramp, and a geodesic sphere: an icosahedron with each face
split into four, twice over, for 320 faces. `ICO_LEVEL` in `icosmesh.c` sets
how many times, from 0 for the icosahedron itself to 4.

- The 68882 rotates and projects the vertices; the 68030 does the backface
  culling, depth-bucket sorting, fixed-point lighting and span filling
- Spans are filled a long (two bitplanes) at a time, by the renderer the
  four demos share in `poly.h`
- All four also come in builds for the TT shifter's smear mode, where a
  pixel of colour 0 takes the colour of the last one to its left that
  isn't, with the same names in `smearmed` (TT medium) and `smearlow` (TT
  low), beside the filled ones in `filled`. Faces are drawn front to back,
  with a pixel only where each visible span starts, and only those pixels
  are cleared (`smear.h`). The cube's big faces make it twice as fast; the
  knot's and jet's small ones save less than keeping track of what's
  hidden costs, so in Hatari they're a little slower
- The sphere's faces never overlap, so its smear builds have nothing to
  keep track of: each pixel belongs to just one face, and a face sets one
  pixel a line. That makes them twice as fast as filling, too

### Grey sphere

The geodesic sphere split twice more, into 5,120 faces, in the TT shifter's
grey mode: each palette entry's low byte is a grey level from 0 to 255, in
place of 4 bits each of red, green and blue, so TT low's 256 colours are
256 greys.

- Every face has a shade of its own: a little ambient light, the diffuse
  light and a highlight, worked out in fixed point from 1.14 normals
- A face's grey is the square root of its light, which spreads the 254
  greys it can use (one more black is smear mode's stop colour) evenly to
  the eye
- It's drawn in smear mode, like `smearlow/ICOSMESH.TOS`, but at this many
  faces that's some 17,000 pixels a frame, in all eight planes. So they're
  drawn in a copy of the screen in TT-RAM, and the lines the sphere covers
  are copied to the screen and cleared in the copy as they go, a long at a
  time
- Set `ICO_LEVEL` to 3 in `icosmesh.c` for 1,280 faces at ~12 fps

### Mandelbrot

An endless zoom into the Mandelbrot set, diving 2× a frame towards one of
five self-similar points until the 68882's 64-bit mantissa runs out at 2^46.
208 colours shine outwards from the VBL without a pixel being redrawn.

- The escape loop is inline asm: 8 FPU instructions an iteration, with z
  kept in 80-bit registers and an escape test every third iteration
- Each frame reuses a quarter of the last one's pixels, and guesses others
  whose neighbours agree
- Smooth colouring comes from log2 tables on the 68030, cheaper than FLOG2
- Any key but Esc shows or hides an info bar, in TOS's own system font

## Running

You'll need an Atari TT030 with a 68882 FPU. Copy the `.TOS` files and the
`filled`, `smearmed` and `smearlow` folders to your TT and run them from the
desktop; Esc quits. The numbers top left are frame
times in ms (split into FPU and painting time in the polygon demos).

To try them in Hatari:

```sh
hatari --machine tt --fpu 68882 --monitor vga --tos "TOS 3.06.img" \
       --memsize 2 --ttram 4 --addr24 off -d dist
```

## Build

The quickest way to build this for yourself is to install
[atarist-toolkit-docker](https://github.com/sidecartridge/atarist-toolkit-docker)
and run:

```sh
stcmd make
```

Outputs the `.TOS` files in the `dist` folder, with the polygon demos in a
folder for each build: `filled`, `smearmed` and `smearlow`. `make TTLOW=1`
fills them in TT low instead, with finer shading but coarser edges (`make
clean` first). Speed and quality settings are `#define`s near the top of each demo
in `src`.

## Licence

Licensed under the GNU GPL v3 — see [LICENSE](../LICENSE). The F-22 model in
`src/f22.h` is from [3DOS](https://github.com/xms0g/3Dos), Copyright (c) 2024
M. Sami GÜRPINAR, under the BSD 3-Clause License.
