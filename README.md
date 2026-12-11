# Atari TT experiments

Experiments with what the Atari TT030 has that an ST doesn't: its 68030 and
68882, TT-RAM, and the TT shifter's 256 colours and special modes, by
[Neil Rackett](https://neilrackett.com/atarist).

## Experiments

### FPU demos

<img src="fpu-demos/docs/mandel.png" width="320" /> <img src="fpu-demos/docs/torus.png" width="320" />

The demos from [atarist-sfp004](https://github.com/neilrackett/atarist-sfp004)
rebuilt for the TT, where the 68882 sits on the 68030's coprocessor bus: a
raymarched torus knot, a faceted knot, a spinning cube, an F-22 and an
endless Mandelbrot zoom, in TT medium and TT low, and a new geodesic sphere.
The polygon demos also come in versions that use the TT shifter's smear
mode instead of filling, and the sphere in one with 5,120 faces in the
shifter's grey mode: 256 greys.

See [fpu-demos](fpu-demos/README.md).

### Undither

<img src="undither/docs/title.png" width="320" /> <img src="undither/docs/title-undithered.png" width="320" />

ST low res programs on a TT, in TT low res, with their dithering turned
into colours as they draw. The program doesn't know: the 68030's MMU keeps
its writes to the video registers, and each frame its screen is redrawn in
256 colours, with every chequerboard shown as the colour it stands for.

See [undither](undither/README.md).

## Build

Each experiment has its own folder, with its own `Makefile` and a README
that says how to build it. All you need for most of them is
[atarist-toolkit-docker](https://github.com/sidecartridge/atarist-toolkit-docker),
then in the experiment's folder:

```sh
stcmd make      # fpu-demos
make            # undither, which runs stcmd itself
```

The programs go in that folder's `dist` folder.

## Licence

Licensed under the GNU GPL v3 — see [LICENSE](LICENSE).
