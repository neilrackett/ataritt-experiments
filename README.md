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
endless Mandelbrot zoom, in TT medium and TT low. The polygon demos also
come in versions that use the TT shifter's smear mode instead of filling.

See [fpu-demos](fpu-demos/README.md).

## Build

Each experiment has its own folder, with its own `Makefile` and README.
The quickest way to build one is to install
[atarist-toolkit-docker](https://github.com/sidecartridge/atarist-toolkit-docker),
then run in its folder:

```sh
stcmd make
```

The programs go in that folder's `dist` folder.

## Licence

Licensed under the GNU GPL v3 — see [LICENSE](LICENSE).
