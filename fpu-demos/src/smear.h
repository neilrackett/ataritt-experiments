/*
 * Copyright (C) 2026 Neil Rackett
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * File: smear.h
 * Description: the polygon demos' rasteriser for the TT shifter's smear
 *              mode, in place of poly.h's fill_poly().
 *
 * In smear mode a pixel of colour 0 shows the colour of the last pixel to
 * its left on the line that isn't 0, so a span of one colour needs just one
 * pixel, where it starts.
 *
 * Polygons go in front to back. Each line keeps the runs of it covered so
 * far, and a span is drawn only in the gaps between them, a pixel at the
 * start of each: a polygon behind others costs only the search. After the
 * last one, a pixel of a STOP colour, one that isn't 0 but looks like the
 * background, goes just past the end of each run, and the background shows
 * from there on.
 *
 * Every pixel set is noted, and two frames later, when the same screen is
 * drawn again, they alone are wiped instead of the whole picture.
 *
 * Include after poly.h, with POLY_NO_FILL defined. Then per frame, on
 * screen buf (0 or 1): smear_begin(), smear_poly() for each polygon, nearest
 * first, and smear_end(). A convex solid, whose faces never overlap, can
 * use smear_tri() for its triangles instead, in any order: each pixel goes
 * to just one, so there are no runs to search.
 */

#ifndef SMEAR_H
#define SMEAR_H

#define SMEAR_RUNS  32           /* a line's slots: a count, then 31 runs */
#ifndef SMEAR_MARKS
#define SMEAR_MARKS 12000        /* pixels a frame can set                */
#endif

/* Pixels s..e of a line. Slot 0 of a line holds how many follow in s. */
typedef struct { short s, e; } SmearRun;

static SmearRun sm_runs[SCREEN_H][SMEAR_RUNS];
static int sm_ylo = SCREEN_H, sm_yhi = -1;   /* lines this frame drew on */

/* The 16-pixel group of each pixel set, a list for each screen. A span
 * sets at most one pixel more than the runs it touches, so a line goes
 * ahead only while there's room for that many. */
static unsigned long *sm_marks[2][SMEAR_MARKS];
static unsigned long **sm_mk, **sm_mk_lim;
static unsigned long **sm_mk_end[2] = { sm_marks[0], sm_marks[1] };

static unsigned long sm_pat[POLY_LONGS], sm_stop[POLY_LONGS];

static void smear_init(int stop)
{
    poly_pat(sm_stop, stop);
}

/* Start a frame on screen buf: clear the groups set when it was last drawn
 * (all of them, so no masks needed) */
static void smear_begin(int buf)
{
    unsigned long **mk = sm_marks[buf], **end = sm_mk_end[buf];
    int k;

    for (; mk < end; mk++) {
        unsigned long *g = *mk;
        for (k = 0; k < POLY_LONGS; k++)
            g[k] = 0;
    }
    sm_mk = sm_marks[buf];
    sm_mk_lim = sm_mk + SMEAR_MARKS - SMEAR_RUNS;
}

/* smear_rows() works on sm_n + 1 lines, from sm_span, sm_row and sm_line */
static const PolySpan *sm_span;
static SmearRun *sm_row;
static unsigned long *sm_line;
static long sm_n;

#define SM_STR_(x) #x
#define SM_STR(x)  SM_STR_(x)
#if POLY_LONGS == 2
/* the group's offset in a line: x / 16 * 8 */
#  define SM_GROUP "and.w #-16,%%d6\n\t" "lsr.w #1,%%d6\n\t"
#  define SM_PLANES                                                     \
    "move.l %%d7,%%d6\n\t" "and.l %c[pat],%%d6\n\t" "or.l %%d6,(%%a3)+\n\t" \
    "and.l %c[pat]+4,%%d7\n\t" "or.l %%d7,(%%a3)\n\t"
#else
/* x / 16 * 16 */
#  define SM_GROUP "and.w #-16,%%d6\n\t"
#  define SM_PLANES                                                     \
    "move.l %%d7,%%d6\n\t" "and.l %c[pat],%%d6\n\t" "or.l %%d6,(%%a3)+\n\t" \
    "move.l %%d7,%%d6\n\t" "and.l %c[pat]+4,%%d6\n\t" "or.l %%d6,(%%a3)+\n\t" \
    "move.l %%d7,%%d6\n\t" "and.l %c[pat]+8,%%d6\n\t" "or.l %%d6,(%%a3)+\n\t" \
    "and.l %c[pat]+12,%%d7\n\t" "or.l %%d7,(%%a3)\n\t"
#endif

/* Each line's span, behind the runs already there: a pixel in sm_pat at
 * the start of every gap it shows through, then the runs it touched are
 * one. In assembly, as the loop has more to keep in registers than GCC
 * manages, and so that it fits the 68030's 256-byte instruction cache. A
 * line with all its runs in use, or with no room left to note its pixels,
 * is left out. */
static void __attribute__((noinline)) smear_rows(void)
{
    __asm__ __volatile__(
        /* d0 x0, d1 x1 (and x0 in its high word: the span as a run), d2
         * x, d3 x1 + 1, d4 the end of the line's runs, d5 lines to go, a0
         * the line's runs, a1 its span, a2 a run the span touches, a4 the
         * line, a5 where the next pixel is noted, a6 the first run the
         * span touches */
        "move.l  %c[mk],%%a5\n\t"
        "move.l  %c[row],%%a0\n\t"
        "move.l  %c[span],%%a1\n\t"
        "move.l  %c[line],%%a4\n\t"
        "move.l  %c[n],%%d5\n"
        "Lrow%=:\n\t"
        "move.l  (%%a1)+,%%d1\n\t"              /* x0 high word, x1 low  */
        "move.l  %%d1,%%d0\n\t"
        "swap    %%d0\n\t"
        "cmpa.l  %c[lim],%%a5\n\t"
        "jcc     Lnext%=\n\t"
        "moveq   #0,%%d4\n\t"
        "move.w  (%%a0),%%d4\n\t"
        "jeq     Lfirst%=\n\t"
        "cmp.w   #" SM_STR(SMEAR_RUNS) " - 1,%%d4\n\t"
        "jeq     Lnext%=\n\t"
        "lea     4(%%a0),%%a6\n\t"
        "lsl.w   #2,%%d4\n\t"
        "add.l   %%a6,%%d4\n\t"
        "move.w  %%d0,%%d3\n\t"
        "subq.w  #1,%%d3\n"
        "Lseek%=:\n\t"                          /* past runs left of it  */
        "cmpa.l  %%d4,%%a6\n\t"
        "jeq     Lfound%=\n\t"
        "cmp.w   2(%%a6),%%d3\n\t"
        "jle     Lfound%=\n\t"
        "addq.l  #4,%%a6\n\t"
        "jra     Lseek%=\n"
        "Lfound%=:\n\t"
        "cmpa.l  %%d4,%%a6\n\t"
        "jeq     Lsome%=\n\t"
        "cmp.w   (%%a6),%%d0\n\t"
        "jlt     Lsome%=\n\t"
        "cmp.w   2(%%a6),%%d1\n\t"
        "jle     Lnext%=\n"                    /* inside a run: hidden  */
        "Lsome%=:\n\t"
        "move.w  %%d0,%%d2\n\t"
        "move.w  %%d1,%%d3\n\t"
        "addq.w  #1,%%d3\n\t"
        "movea.l %%a6,%%a2\n"
        "Lgaps%=:\n\t"                          /* each run it touches   */
        "cmpa.l  %%d4,%%a2\n\t"
        "jeq     Ltail%=\n\t"
        "move.w  (%%a2),%%d7\n\t"
        "cmp.w   %%d3,%%d7\n\t"
        "jgt     Ltail%=\n\t"
        "cmp.w   %%d2,%%d7\n\t"
        "jle     Lcover%=\n\t"
        "jbsr    Lmark%=\n"                     /* a gap before it       */
        "Lcover%=:\n\t"
        "move.w  2(%%a2),%%d7\n\t"
        "cmp.w   %%d2,%%d7\n\t"
        "jlt     1f\n\t"
        "move.w  %%d7,%%d2\n\t"
        "addq.w  #1,%%d2\n"
        "1:\n\t"
        "addq.l  #4,%%a2\n\t"
        "jra     Lgaps%=\n"
        "Ltail%=:\n\t"
        "cmp.w   %%d3,%%d2\n\t"
        "jge     Ljoin%=\n\t"
        "jbsr    Lmark%=\n"                     /* a gap after them      */
        "Ljoin%=:\n\t"
        "move.l  %%a2,%%d7\n\t"
        "sub.l   %%a6,%%d7\n\t"
        "subq.l  #4,%%d7\n\t"
        "jne     Lother%=\n\t"
        "cmp.w   (%%a6),%%d0\n\t"               /* one run: it grows     */
        "jge     1f\n\t"
        "move.w  %%d0,(%%a6)\n"
        "1:\n\t"
        "cmp.w   2(%%a6),%%d1\n\t"
        "jle     Lnext%=\n\t"
        "move.w  %%d1,2(%%a6)\n"
        "Lnext%=:\n\t"
        "lea     " SM_STR(SCANLINE_BYTES) "(%%a4),%%a4\n\t"
        "lea     " SM_STR(SMEAR_RUNS) " * 4(%%a0),%%a0\n\t"
        "dbf     %%d5,Lrow%=\n\t"
        "move.l  %%a5,%c[mk]\n\t"
        "jra     Ldone%=\n"
        "Lmark%=:\n\t"                          /* pixel x in sm_pat     */
        "moveq   #15,%%d6\n\t"
        "and.w   %%d2,%%d6\n\t"
        "move.l  #0x80008000,%%d7\n\t"
        "lsr.l   %%d6,%%d7\n\t"                 /* its bit in each word  */
        "move.w  %%d2,%%d6\n\t"
        SM_GROUP
        "lea     (%%a4,%%d6.w),%%a3\n\t"
        "move.l  %%a3,(%%a5)+\n\t"
        SM_PLANES
        "rts\n"
        "Lfirst%=:\n\t"                         /* the line's first run  */
        "move.w  %%d0,%%d2\n\t"
        "jbsr    Lmark%=\n\t"
        "move.l  %%d1,4(%%a0)\n\t"
        "move.w  #1,(%%a0)\n\t"
        "jra     Lnext%=\n"
        "Lother%=:\n\t"
        "jpl     Lmerge%=\n\t"
        "movea.l %%d4,%%a3\n"                   /* none: a new run at a6 */
        "1:\n\t"
        "cmpa.l  %%a6,%%a3\n\t"
        "jeq     2f\n\t"
        "subq.l  #4,%%a3\n\t"
        "move.l  (%%a3),4(%%a3)\n\t"
        "jra     1b\n"
        "2:\n\t"
        "move.l  %%d1,(%%a6)\n\t"
        "addq.w  #1,(%%a0)\n\t"
        "jra     Lnext%=\n"
        "Lmerge%=:\n\t"                         /* several: they're one  */
        "cmp.w   (%%a6),%%d0\n\t"
        "jge     1f\n\t"
        "move.w  %%d0,(%%a6)\n"
        "1:\n\t"
        "move.w  -2(%%a2),%%d7\n\t"
        "cmp.w   %%d7,%%d1\n\t"
        "jle     2f\n\t"
        "move.w  %%d1,%%d7\n"
        "2:\n\t"
        "move.w  %%d7,2(%%a6)\n\t"
        "lea     4(%%a6),%%a3\n"
        "3:\n\t"
        "cmpa.l  %%d4,%%a2\n\t"
        "jeq     4f\n\t"
        "move.l  (%%a2)+,(%%a3)+\n\t"
        "jra     3b\n"
        "4:\n\t"
        "move.l  %%a3,%%d7\n\t"
        "sub.l   %%a0,%%d7\n\t"
        "lsr.l   #2,%%d7\n\t"
        "subq.w  #1,%%d7\n\t"
        "move.w  %%d7,(%%a0)\n\t"
        "jra     Lnext%=\n"
        "Ldone%=:"
        :
        : [mk] "i"(&sm_mk), [lim] "i"(&sm_mk_lim), [row] "i"(&sm_row),
          [span] "i"(&sm_span), [line] "i"(&sm_line), [n] "i"(&sm_n),
          [pat] "i"(sm_pat)
        : "d0", "d1", "d2", "d3", "d4", "d5", "d6", "d7",
          "a0", "a1", "a2", "a3", "a4", "a5", "a6", "cc", "memory");
}

/* A convex polygon of n screen vertices in colour c, behind those already
 * drawn this frame */
static void __attribute__((unused))
smear_poly(unsigned char *scr, const short *xs, const short *ys, int n, int c)
{
    int ymin = SCREEN_H, ymax = -1;
    int k, y;

    for (k = 0; k < n; k++) {
        if (ys[k] < ymin) ymin = ys[k];
        if (ys[k] > ymax) ymax = ys[k];
    }
    if (ymin < 0) ymin = 0;
    if (ymax > SCREEN_H - 1) ymax = SCREEN_H - 1;
    if (ymax < ymin) return;
    for (y = ymin; y <= ymax; y++) { span[y].min = SCREEN_W; span[y].max = -1; }
    for (k = 0; k < n; k++) {
        int k1 = k + 1 < n ? k + 1 : 0;
        trace_edge(xs[k], ys[k], xs[k1], ys[k1]);
    }
    poly_pat(sm_pat, c);
    sm_span = span + ymin;
    sm_row = sm_runs[ymin];
    sm_line = (unsigned long *)(scr + ymin * SCANLINE_BYTES);
    sm_n = ymax - ymin;
    smear_rows();
    if (ymin < sm_ylo) sm_ylo = ymin;
    if (ymax > sm_yhi) sm_yhi = ymax;
}

/* How far right smear_tri()'s triangles reach on each line: the first
 * pixel past them, or 0 */
static short sm_tri_end[SCREEN_H];

/* Lines y0 to y1 - 1 of a triangle for smear_tri(), from line, between
 * edges at xl and xr (16.16) that step dl and dr a line: on each, the
 * triangle's first pixel, x0 = xl rounded up, if it reaches x1 = xr
 * rounded up, and the line's end made to reach x1. In assembly, as
 * smear_rows() is: GCC's loop is half as long again. */
static long sm_xl, sm_dl, sm_xr, sm_dr;
static short *sm_te;

static void __attribute__((noinline)) sm_tri_rows(void)
{
    __asm__ __volatile__(
        /* d0 lines to go, d1 xr and d2 xl, less a pixel (for the rounding
         * up), d3 x0, d4 x1, d5 a pixel's mask in both words, a0 the
         * line's end, a1 dl, a2 dr, a4 the line, a5 where the next pixel
         * is noted */
        "move.l  %c[mk],%%a5\n\t"
        "move.l  %c[te],%%a0\n\t"
        "move.l  %c[line],%%a4\n\t"
        "move.l  %c[n],%%d0\n\t"
        "move.l  %c[xl],%%d2\n\t"
        "add.l   #0xFFFF,%%d2\n\t"
        "move.l  %c[xr],%%d1\n\t"
        "add.l   #0xFFFF,%%d1\n\t"
        "move.l  %c[dl],%%a1\n\t"
        "move.l  %c[dr],%%a2\n\t"
        "move.l  #0x80008000,%%d5\n"
    "1:\n\t"
        "move.l  %%d2,%%d3\n\t"
        "swap    %%d3\n\t"
        "move.l  %%d1,%%d4\n\t"
        "swap    %%d4\n\t"
        "cmp.w   %%d3,%%d4\n\t"
        "jle     3f\n\t"
        "moveq   #15,%%d6\n\t"
        "and.w   %%d3,%%d6\n\t"
        "move.l  %%d5,%%d7\n\t"
        "lsr.l   %%d6,%%d7\n\t"
        "move.w  %%d3,%%d6\n\t"
        SM_GROUP
        "lea     (%%a4,%%d6.w),%%a3\n\t"
        "move.l  %%a3,(%%a5)+\n\t"
        SM_PLANES
        "cmp.w   (%%a0),%%d4\n\t"
        "jle     3f\n\t"
        "move.w  %%d4,(%%a0)\n"
    "3:\n\t"
        "add.l   %%a1,%%d2\n\t"
        "add.l   %%a2,%%d1\n\t"
        "lea     " SM_STR(SCANLINE_BYTES) "(%%a4),%%a4\n\t"
        "addq.l  #2,%%a0\n\t"
        "dbf     %%d0,1b\n\t"
        "move.l  %%a5,%c[mk]"
        :
        : [mk] "i"(&sm_mk), [te] "i"(&sm_te), [line] "i"(&sm_line),
          [n] "i"(&sm_n), [xl] "i"(&sm_xl), [dl] "i"(&sm_dl),
          [xr] "i"(&sm_xr), [dr] "i"(&sm_dr), [pat] "i"(sm_pat)
        : "d0", "d1", "d2", "d3", "d4", "d5", "d6", "d7",
          "a0", "a1", "a2", "a3", "a4", "a5", "cc", "memory");
}

static void sm_tri_part(unsigned long *line, int y0, int y1,
                        long xl, long dl, long xr, long dr)
{
    sm_line = line;
    sm_te = sm_tri_end + y0;
    sm_n = y1 - y0 - 1;
    sm_xl = xl; sm_dl = dl;
    sm_xr = xr; sm_dr = dr;
    sm_tri_rows();
}

/* A triangle in colour c, for a convex solid's faces that face the viewer,
 * in place of smear_poly(). They never overlap, so each pixel can go to
 * just one of them with no runs to search: lines from the top vertex's
 * down to the bottom one's, not including it, and on each, from the left
 * edge's x rounded up to the right edge's, not including that. Each edge
 * is stepped down from its top vertex, so the triangles either side of it
 * round it alike, and only the first pixel of each line is set. The order
 * they come in makes no difference. They must be on the screen. */
static void __attribute__((unused))
smear_tri(unsigned char *scr, const short *xs, const short *ys, int c)
{
    int t = 0, m = 1, b = 2, k;
    long cross, dlong, xt;
    unsigned long *line;

    if (ys[m] < ys[t]) { k = t; t = m; m = k; }       /* top, middle, bottom */
    if (ys[b] < ys[m]) { k = m; m = b; b = k; }
    if (ys[m] < ys[t]) { k = t; t = m; m = k; }
    if (ys[t] == ys[b] || ys[t] < 0 || ys[b] > SCREEN_H
        || sm_mk + (ys[b] - ys[t]) > sm_mk_lim)
        return;
    /* < 0: the middle vertex is left of the long edge, top to bottom */
    cross = (long)(xs[m] - xs[t]) * (ys[b] - ys[t])
          - (long)(ys[m] - ys[t]) * (xs[b] - xs[t]);
    if (cross == 0)
        return;
    poly_pat(sm_pat, c);
    xt = (long)xs[t] << 16;
    dlong = ((long)(xs[b] - xs[t]) << 16) / (ys[b] - ys[t]);
    line = (unsigned long *)(scr + ys[t] * SCANLINE_BYTES);
    if (ys[m] > ys[t]) {
        long d = ((long)(xs[m] - xs[t]) << 16) / (ys[m] - ys[t]);
        if (cross < 0)
            sm_tri_part(line, ys[t], ys[m], xt, d, xt, dlong);
        else
            sm_tri_part(line, ys[t], ys[m], xt, dlong, xt, d);
    }
    if (ys[b] > ys[m]) {
        long d = ((long)(xs[b] - xs[m]) << 16) / (ys[b] - ys[m]);
        long xm = (long)xs[m] << 16, xlong = xt + dlong * (ys[m] - ys[t]);
        line += (ys[m] - ys[t]) * (SCANLINE_BYTES / 4);
        if (cross < 0)
            sm_tri_part(line, ys[m], ys[b], xm, d, xlong, dlong);
        else
            sm_tri_part(line, ys[m], ys[b], xlong, dlong, xm, d);
    }
    if (ys[t] < sm_ylo) sm_ylo = ys[t];
    if (ys[b] - 1 > sm_yhi) sm_yhi = ys[b] - 1;
}

/* A STOP pixel at x of line, noted at mk */
static inline unsigned long **sm_stop_at(unsigned long *line, int x,
                                         unsigned long **mk)
{
    if (x < SCREEN_W) {
        unsigned long m = 0x80008000UL >> (x & 15);
        unsigned long *g = line + (x >> 4) * POLY_LONGS;
        int k;
        for (k = 0; k < POLY_LONGS; k++)
            g[k] |= sm_stop[k] & m;
        *mk++ = g;
    }
    return mk;
}

/* After the last polygon: a STOP pixel just past each run, or where
 * smear_tri()'s triangles end, and the runs are done with */
static void smear_end(unsigned char *scr, int buf)
{
    unsigned long *line = (unsigned long *)(scr + sm_ylo * SCANLINE_BYTES);
    unsigned long **mk = sm_mk;
    int y;

    for (y = sm_ylo; y <= sm_yhi; y++, line += SCANLINE_BYTES / 4) {
        SmearRun *r = sm_runs[y] + 1, *end = r + sm_runs[y][0].s;
        if (mk < sm_mk_lim) {
            for (; r < end; r++)
                mk = sm_stop_at(line, r->e + 1, mk);
            if (sm_tri_end[y])
                mk = sm_stop_at(line, sm_tri_end[y], mk);
        }
        sm_runs[y][0].s = 0;
        sm_tri_end[y] = 0;
    }
    sm_ylo = SCREEN_H;
    sm_yhi = -1;
    sm_mk_end[buf] = sm_mk = mk;
}

/* The w x h box top left in STOP, for something drawn over it that has
 * gaps (the ms digits), so they don't smear */
static void smear_box(unsigned char *scr, int w, int h)
{
    int y, g, k;

    for (y = 0; y < h; y++) {
        unsigned long *row = (unsigned long *)(scr + y * SCANLINE_BYTES);
        for (g = 0; g < w / 16; g++)
            for (k = 0; k < POLY_LONGS; k++)
                row[g * POLY_LONGS + k] = sm_stop[k];
    }
}

#endif /* SMEAR_H */
