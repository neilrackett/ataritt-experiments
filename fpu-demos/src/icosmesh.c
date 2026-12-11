/*
 * Copyright (C) 2026 Neil Rackett
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/*
 * ICOSMESH.C - flat-shaded geodesic sphere for the Atari TT
 *
 * An icosahedron with each triangle split into four, ICO_LEVEL times over,
 * and the new corners pushed out onto the sphere: 320 faces and 162
 * vertices at level 2, or the plain icosahedron's 20 and 12 at level 0.
 * The cube's pipeline: the 68882 transforms and projects the vertices; the
 * 68030 does integer backface culling, fixed-point lighting, and span fills
 * at 640x480 in TT medium res (or in TT low, 320x480 in 256 colours, with
 * TTLOW=1). A sphere is convex, so backface culling alone gives correct
 * visibility - no depth sort.
 *
 * The TT's 68882 sits on the 68030's coprocessor bus, so the transform is
 * plain C built -m68881: the compiler issues real FPU instructions and keeps
 * the intermediates in FP0-FP7 by itself.
 *
 * Built with SMEAR=1 (dist/smearmed, or dist/smearlow in TT low), it uses
 * the TT shifter's smear mode instead of filling: smear.h's smear_tri()
 * draws a pixel where each face's span starts and one where the sphere
 * ends, and clears only those. The faces never overlap, so it has none of
 * the work of hiding one behind another that the knot and the jet have.
 *
 * Built with GREY=1 (dist/GREYSPHR.TOS), it's split four times over, for
 * 5,120 faces and 2,562 vertices, and shaded in TT low's 256 colours as
 * 256 greys: the TT shifter's grey mode makes each palette entry an 8-bit
 * grey level, in place of 4 bits each of red, green and blue. Every face
 * then has a shade of its own, with a highlight on top of the diffuse
 * light. It's smear mode, drawn in a shadow of the screen (see shadow[]).
 *
 * White numbers top left: total frame ms, FPU transform ms, paint ms
 * (200 Hz system tick).
 */

#include <string.h>
#include <mint/osbind.h>

#include "atari_tt.h"
#include "sintab.h"

#ifndef GREY
#define GREY 0            /* 256 greys: smear mode in TT low, drawn in a
                             shadow of the screen in TT-RAM               */
#endif

/* ---------- geometry ---------- */
#ifndef ICO_LEVEL
#  if GREY
#    define ICO_LEVEL 4   /* times each face is split in four: 0 to 4       */
#  else
#    define ICO_LEVEL 2
#  endif
#endif
#if ICO_LEVEL < 0 || ICO_LEVEL > 4
#  error ICO_LEVEL must be 0 to 4
#endif
#define NF (20 << (2 * ICO_LEVEL))
#define NV (NF / 2 + 2)   /* Euler: V - E + F = 2, with E = 3F/2            */

#define SPHERE_R 1.30f    /* the cube's bounding sphere                     */
#define CAM_DIST 3.0f
#define PROJ_F   432.0f   /* |y'|/zc over that sphere is at most 0.481:
                             +/-208 of the 480 lines; x as wide, in TT med's
                             square pixels or half as many of TT low's      */

/* ---------- screen: TT medium res, or TT low with -DTTLOW=1 ---------- */
#ifndef TTLOW
#define TTLOW GREY
#endif
#if !TTLOW
#  define SCREEN_W   640
#  define PLANES     4
#  define VIDEO_MODE TT_MODE_TTMED
#  define X_ASPECT   1.0f             /* square pixels                  */
#  define SHADE_LO   2                /* lit faces: palette 2..15       */
#  define SHADE_N    14
#  define SHADE_BIAS 0
#  define DIGITS_W   48
#else
#  define SCREEN_W   320
#  define PLANES     8
#  define VIDEO_MODE TT_MODE_TTLOW
#  define X_ASPECT   0.5f             /* pixels twice as wide as tall   */
#  define SHADE_LO   1                /* lit faces: palette 1..48       */
#  define SHADE_N    48
/* The 16 colours' shade k covers n.l*13 in [k, k+1): TT low's shades are
 * taken from the middle of each, half a step on, so faces keep the
 * brightness they have in 16 colours and only the steps get finer */
#  define SHADE_BIAS (0x10000L / 26)
#  define DIGITS_W   32
#endif
#ifndef SMEAR
#define SMEAR GREY
#endif
#if GREY && !(TTLOW && SMEAR)
#  error GREY is a smear mode build in TT low, whose 256 colours are the greys
#endif
#define SCREEN_H       480
#define CENTRE_X       (SCREEN_W / 2)
#define CENTRE_Y       (SCREEN_H / 2)
#define SCANLINE_BYTES TT_LINE_BYTES

#if SMEAR
#  define POLY_NO_FILL
#  if ICO_LEVEL > 3
#    define SMEAR_MARKS 48000  /* a pixel for each line of each face: some
                                  17,000 at level 4, and room to spare     */
#  elif ICO_LEVEL > 2
#    define SMEAR_MARKS 24000  /* and level 3 has twice smear.h's room's
                                  worth                                    */
#  endif
#  include "poly.h"
#  include "smear.h"
#else
#  include "poly.h"
#endif

/* ---------- palette: the cyan->white ramp of the other demos ---------- */
/* Its 14 lit colours as 4-bit levels: TT med shows them as they are, TT low
 * spreads SHADE_N shades along them */
static const unsigned char ramp_keys[14][3] = {
    { 0, 3, 4 }, { 0, 4, 6 }, { 1, 6, 8 }, { 1, 7, 9 }, { 2, 8, 10 },
    { 2, 9, 11 }, { 3, 10, 12 }, { 4, 11, 13 }, { 5, 12, 14 }, { 7, 13, 15 },
    { 9, 14, 15 }, { 11, 14, 15 }, { 13, 15, 15 }, { 15, 15, 15 },
};
static unsigned short palette[256];

#if GREY
/* Colour n is grey level n, 0 black to 255 white, but for 1: smear mode's
 * STOP, a black that isn't colour 0. So the faces have 254 greys, 2 to 255,
 * and the ms digits are as white as the brightest. */
#define STOP 1

static void build_palette(void)
{
    int i;

    for (i = 2; i < 256; i++)
        palette[i] = (unsigned short)i;
    palette[0] = palette[STOP] = 0;
}
#else
/* Smear mode's STOP: a black that isn't colour 0, free in both palettes */
#define STOP (TTLOW ? 254 : 1)

static void build_palette(void)
{
#if !TTLOW
    int i;
    for (i = 0; i < SHADE_N; i++)           /* 15, the last, is white */
        palette[SHADE_LO + i] = (unsigned short)(ramp_keys[i][0] << 8
                                | ramp_keys[i][1] << 4 | ramp_keys[i][2]);
#else
    tt_ramp(palette + SHADE_LO, SHADE_N, ramp_keys, 14);
    palette[255] = 0xFFF;                   /* the ms digits          */
#endif
    palette[STOP] = 0x000;
}
#endif /* GREY */

/* ---------- vec3 ---------- */
typedef struct { float x, y, z; } Vec3;

/* ---------- mesh ---------- */
static Vec3 overts[NV];
/* Unit vectors in fixed point: 8.8, or 1.14 for GREY, where 256 steps of
 * n.l and n.h would show as bands in the greys and the highlight */
#define ONE (GREY ? 16384.0f : 256.0f)

static short fnorm_fix[NF][3];        /* object-space face normals, ONE long */
static unsigned short fvert[NF][3];   /* triangle vertex indices, outward winding */
static int nverts, nfaces;

static short vsx[NV], vsy[NV];        /* per-frame screen coordinates */

/* A new vertex in the direction of (x, y, z), on the sphere */
static int sphere_vertex(float x, float y, float z)
{
    float s = SPHERE_R / __builtin_sqrtf(x * x + y * y + z * z);

    overts[nverts].x = x * s;
    overts[nverts].y = y * s;
    overts[nverts].z = z * s;
    return nverts++;
}

/* The edges split so far, by their two ends, and the vertex made in the
 * middle of each: the face on the other side of an edge finds it here.
 * Every vertex past the first 12 is one, so they never fill half of it. */
#define EDGE_HASH 8192    /* a power of 2, at least twice NV               */
static unsigned long edge_key[EDGE_HASH];   /* (a + 1) << 16 | b, a < b;
                                               0 for none                 */
static unsigned short edge_mid[EDGE_HASH];

static int midpoint(int a, int b)
{
    unsigned long key;
    unsigned h;

    if (a > b) { int t = a; a = b; b = t; }
    key = (unsigned long)(a + 1) << 16 | (unsigned)b;
    h = (unsigned)(key * 2654435761UL >> 16) & (EDGE_HASH - 1);
    while (edge_key[h]) {
        if (edge_key[h] == key)
            return edge_mid[h];
        h = (h + 1) & (EDGE_HASH - 1);
    }
    edge_key[h] = key;
    return edge_mid[h] = (unsigned short)sphere_vertex(
        overts[a].x + overts[b].x, overts[a].y + overts[b].y,
        overts[a].z + overts[b].z);
}

static void build_mesh(void)
{
    /* the icosahedron: three golden rectangles, (0, +-1, +-g) and turns */
    static const signed char corner[12][3] = {
        { -1,  2,  0 }, {  1,  2,  0 }, { -1, -2,  0 }, {  1, -2,  0 },
        {  0, -1,  2 }, {  0,  1,  2 }, {  0, -1, -2 }, {  0,  1, -2 },
        {  2,  0, -1 }, {  2,  0,  1 }, { -2,  0, -1 }, { -2,  0,  1 },
    };
    static const unsigned char face[20][3] = {
        { 0, 11, 5 }, { 0, 5, 1 }, { 0, 1, 7 }, { 0, 7, 10 }, { 0, 10, 11 },
        { 1, 5, 9 }, { 5, 11, 4 }, { 11, 10, 2 }, { 10, 7, 6 }, { 7, 1, 8 },
        { 3, 9, 4 }, { 3, 4, 2 }, { 3, 2, 6 }, { 3, 6, 8 }, { 3, 8, 9 },
        { 4, 9, 5 }, { 2, 4, 11 }, { 6, 2, 10 }, { 8, 6, 7 }, { 9, 8, 1 },
    };
    static unsigned short split[NF / 4 > 20 ? NF / 4 : 20][3];
    const float g = 1.6180340f;       /* the golden ratio: 2 above means g */
    int i, f, k, level;

    nverts = 0;
    for (i = 0; i < 12; i++) {
        float c[3];
        for (k = 0; k < 3; k++)
            c[k] = corner[i][k] == 2 ? g : corner[i][k] == -2 ? -g : corner[i][k];
        (void)sphere_vertex(c[0], c[1], c[2]);
    }
    for (f = 0; f < 20; f++)
        for (k = 0; k < 3; k++)
            fvert[f][k] = face[f][k];
    nfaces = 20;

    /* each face into four: one in each corner, and one in the middle */
    for (level = 0; level < ICO_LEVEL; level++) {
        memcpy(split, fvert, (size_t)nfaces * sizeof fvert[0]);
        for (f = 0; f < nfaces; f++) {
            int a = split[f][0], b = split[f][1], c = split[f][2];
            int ab = midpoint(a, b), bc = midpoint(b, c), ca = midpoint(c, a);
            unsigned short *t = fvert[f * 4];
            t[0] = a;  t[1] = ab; t[2] = ca;  t += 3;
            t[0] = b;  t[1] = bc; t[2] = ab;  t += 3;
            t[0] = c;  t[1] = ca; t[2] = bc;  t += 3;
            t[0] = ab; t[1] = bc; t[2] = ca;
        }
        nfaces *= 4;
    }

    for (f = 0; f < nfaces; f++) {
        Vec3 v0 = overts[fvert[f][0]], v1 = overts[fvert[f][1]],
             v2 = overts[fvert[f][2]], e1, e2, n;
        float inv;
        e1.x = v1.x - v0.x; e1.y = v1.y - v0.y; e1.z = v1.z - v0.z;
        e2.x = v2.x - v0.x; e2.y = v2.y - v0.y; e2.z = v2.z - v0.z;
        n.x = e1.y * e2.z - e1.z * e2.y;
        n.y = e1.z * e2.x - e1.x * e2.z;
        n.z = e1.x * e2.y - e1.y * e2.x;
        /* the sphere is centred on the origin, so n.v0 > 0 means outward:
         * flip the winding to match, as the cube does */
        if (n.x * v0.x + n.y * v0.y + n.z * v0.z < 0.0f) {
            unsigned short t = fvert[f][1];
            fvert[f][1] = fvert[f][2];
            fvert[f][2] = t;
            n.x = -n.x; n.y = -n.y; n.z = -n.z;
        }
        inv = ONE / __builtin_sqrtf(n.x * n.x + n.y * n.y + n.z * n.z);
        fnorm_fix[f][0] = (short)(int)(n.x * inv);
        fnorm_fix[f][1] = (short)(int)(n.y * inv);
        fnorm_fix[f][2] = (short)(int)(n.z * inv);
    }
}

/* ---------- per-frame rotation matrix (Rx * Ry) ---------- */
static float mrot[9];

static void build_matrix(int ay, int ax)
{
    float cy = lut_cos(ay), sy = lut_sin(ay);
    float cx = lut_cos(ax), sx = lut_sin(ax);
    mrot[0] = cy;         mrot[1] = 0.0f; mrot[2] = sy;
    mrot[3] = sx * sy;    mrot[4] = cx;   mrot[5] = -sx * cy;
    mrot[6] = -cx * sy;   mrot[7] = sx;   mrot[8] = cx * cy;
}

/* ---------- vertex transform + perspective, on the 68882 ---------- */
/* No depth out: a convex solid is fully visibility-sorted by backface
 * culling. Returns the vertices' screen bounding box for the next clear. */
static void xform_vertices(short box[4])
{
    const float m0 = mrot[0] * X_ASPECT, m2 = mrot[2] * X_ASPECT;   /* x' in pixels */
    const float m3 = mrot[3], m4 = mrot[4], m5 = mrot[5];
    const float m6 = mrot[6], m7 = mrot[7], m8 = mrot[8];
    short x0 = SCREEN_W, y0 = SCREEN_H, x1 = -1, y1 = -1;
    int v;

    for (v = 0; v < NV; v++) {
        const float x = overts[v].x, y = overts[v].y, z = overts[v].z;
        /* mrot[1] is structurally 0 for Rx*Ry: term dropped */
        float zc = CAM_DIST - (m6 * x + m7 * y + m8 * z);
        float f = PROJ_F / zc;
        short sx = (short)(CENTRE_X + (int)((m0 * x + m2 * z) * f));
        short sy = (short)(CENTRE_Y - (int)((m3 * x + m4 * y + m5 * z) * f));
        vsx[v] = sx;
        vsy[v] = sy;
        if (sx < x0) x0 = sx;
        if (sx > x1) x1 = sx;
        if (sy < y0) y0 = sy;
        if (sy > y1) y1 = sy;
    }
    box[0] = x0; box[1] = y0; box[2] = x1; box[3] = y1;
}

/* ---------- per-face lighting, integer (as knotmesh.c) ---------- */
static const Vec3 LIGHT = { 0.577f, 0.577f, 0.577f };
static short lobj_fix[3];        /* the light in object space, ONE long */

static void build_light(void)
{
    /* L_obj = R^T * L (rows of R dotted as columns), then to fixed point */
    lobj_fix[0] = (short)(int)(ONE * (mrot[0] * LIGHT.x + mrot[3] * LIGHT.y
                                         + mrot[6] * LIGHT.z));
    lobj_fix[1] = (short)(int)(ONE * (mrot[1] * LIGHT.x + mrot[4] * LIGHT.y
                                         + mrot[7] * LIGHT.z));
    lobj_fix[2] = (short)(int)(ONE * (mrot[2] * LIGHT.x + mrot[5] * LIGHT.y
                                         + mrot[8] * LIGHT.z));
}

#if GREY
/* Light in linear terms, 0 to LIN_MAX: a little ambient, the light's
 * diffuse n.l, and a Blinn-Phong highlight on the half-way vector between
 * it and the viewer, (n.h)^SHINE. The palette's grey levels are even
 * steps of voltage, so a face's grey is the square root of its light (a
 * gamma of 2), which spends the 254 greys evenly on what the eye sees. */
#define LIN_MAX   4095
#define AMBIENT   0.02f
#define DIFFUSE   0.55f
#define SPECULAR  0.45f
#define SHINE     40

#define SPEC_N    1024                      /* steps of n.h from 0 to 1     */

static short hobj_fix[3];                   /* half vector, object space    */
static unsigned short spec_lin[SPEC_N + 1]; /* n.h in SPEC_Nths -> light    */
static unsigned char grey_of[LIN_MAX + 1];  /* light -> colour 2..255       */

static void build_grey(void)
{
    int i, k;

    for (i = 0; i <= SPEC_N; i++) {
        float t = i / (float)SPEC_N, p = 1.0f;
        for (k = 0; k < SHINE; k++)
            p *= t;
        spec_lin[i] = (unsigned short)(int)(SPECULAR * LIN_MAX * p + 0.5f);
    }
    for (i = 0; i <= LIN_MAX; i++) {
        int g = (int)(255.0f * __builtin_sqrtf(i / (float)LIN_MAX) + 0.5f);
        grey_of[i] = (unsigned char)(g < 2 ? 2 : g);
    }
}

/* The half-way vector, as build_light() does the light: the viewer is
 * along +z, so it's L + (0, 0, 1), normalised */
static void build_half(void)
{
    const float n = 1.0f / __builtin_sqrtf(LIGHT.x * LIGHT.x + LIGHT.y * LIGHT.y
                                           + (LIGHT.z + 1.0f) * (LIGHT.z + 1.0f));
    const float hx = LIGHT.x * n, hy = LIGHT.y * n, hz = (LIGHT.z + 1.0f) * n;

    hobj_fix[0] = (short)(int)(ONE * (mrot[0] * hx + mrot[3] * hy + mrot[6] * hz));
    hobj_fix[1] = (short)(int)(ONE * (mrot[1] * hx + mrot[4] * hy + mrot[7] * hz));
    hobj_fix[2] = (short)(int)(ONE * (mrot[2] * hx + mrot[5] * hy + mrot[8] * hz));
}

static int face_colour(int f)
{
    const short *n = fnorm_fix[f];
    long d = (long)n[0] * lobj_fix[0] + (long)n[1] * lobj_fix[1]
           + (long)n[2] * lobj_fix[2];               /* 2.28 */
    long h = (long)n[0] * hobj_fix[0] + (long)n[1] * hobj_fix[1]
           + (long)n[2] * hobj_fix[2];
    long lin = (long)(AMBIENT * LIN_MAX);

    if (d > 0) {
        lin += ((d >> 12) * (long)(DIFFUSE * LIN_MAX)) >> 16;
        if (h > 0)
            lin += spec_lin[h >= 1L << 28 ? SPEC_N : h >> 18];
    }
    if (lin > LIN_MAX) lin = LIN_MAX;
    return grey_of[lin];
}
#else
static int face_colour(int f)
{
    long d = (long)fnorm_fix[f][0] * lobj_fix[0]
           + (long)fnorm_fix[f][1] * lobj_fix[1]
           + (long)fnorm_fix[f][2] * lobj_fix[2];   /* 16.16 */
    long idx;
    if (d <= SHADE_BIAS)
        return SHADE_LO;             /* facing away from the light */
    idx = SHADE_LO + (((d - SHADE_BIAS) * (SHADE_N - 1)) >> 16);
    if (idx > SHADE_LO + SHADE_N - 1) idx = SHADE_LO + SHADE_N - 1;
    return (int)idx;
}
#endif /* GREY */

/* ---------- render one frame ---------- */
static unsigned long xform_ms;
static unsigned long paint_ms;

#if GREY
/* At level 4 smear mode sets some 17,000 pixels a frame, each in all eight
 * planes: four long reads and writes, of ST-RAM if done in place, and four
 * more writes to clear it two frames later. So they go in a shadow of the
 * screen in the program's own memory, TT-RAM where there is some, which
 * the 68030 doesn't share with the video. Then the lines the sphere covers
 * are copied to the screen a long at a time, overwriting what was there
 * two frames ago, and cleared in the shadow as they go: a long for each 16
 * pixels, where clearing the pixels set would take four for each one. So
 * the shadow is blank but for the frame being drawn, and smear_begin() has
 * nothing to clear.
 *
 * TOS loads a program on any even address, so the shadow starts on a
 * 16-byte boundary of the room for it, and no long spans two. */
static unsigned long shadow_room[TT_SCREEN_BYTES / 4 + 4];
static unsigned long *shadow;

/* The shadow's groups from x0 to x1, lines y0 to y1, onto the screen */
static void shadow_copy(unsigned char *scr, int x0, int y0, int x1, int y1)
{
    unsigned long *s, *d;
    int n, y;

    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > SCREEN_W - 1) x1 = SCREEN_W - 1;
    if (y1 > SCREEN_H - 1) y1 = SCREEN_H - 1;
    if (x1 < x0 || y1 < y0)
        return;
    n = ((x1 >> 4) - (x0 >> 4) + 1) * POLY_LONGS;
    s = shadow + y0 * (SCANLINE_BYTES / 4) + (x0 >> 4) * POLY_LONGS;
    d = (unsigned long *)(scr + y0 * SCANLINE_BYTES) + (x0 >> 4) * POLY_LONGS;
    for (y = y0; y <= y1; y++, s += SCANLINE_BYTES / 4, d += SCANLINE_BYTES / 4) {
        unsigned long *a = s, *b = d;
        int k;
        for (k = 0; k < n; k += 4, a += 4, b += 4) {
            b[0] = a[0]; a[0] = 0; b[1] = a[1]; a[1] = 0;
            b[2] = a[2]; a[2] = 0; b[3] = a[3]; a[3] = 0;
        }
    }
}
#endif

/* No blitter on the TT, so the 68030 clears - only the box last drawn in */
static void render_frame(unsigned char *scr, int buf, short box[4], int angle_y, int angle_x)
{
#if GREY
    unsigned char *const draw_scr = scr;
#endif
    unsigned long t0, t1;
    int f;
#if GREY
    /* the screen's box from two frames ago, to be overwritten */
    const short old[4] = { box[0], box[1], box[2], box[3] };

    scr = (unsigned char *)shadow;
    buf = 0;
    sm_mk_end[0] = sm_marks[0];     /* shadow_copy() cleared them */
#endif

#if SMEAR
    smear_begin(buf);
#else
    (void)buf;
    tt_clear_box(scr, PLANES, box[0], box[1], box[2], box[3]);
#endif
    t0 = TT_HZ200;
    build_matrix(angle_y, angle_x);
    build_light();
#if GREY
    build_half();
#endif
    xform_vertices(box);
    xform_ms = (TT_HZ200 - t0) * 5UL;

    t1 = TT_HZ200;
    /* convex: backface culling is the whole visibility story */
    for (f = 0; f < NF; f++) {
        int v0 = fvert[f][0], v1 = fvert[f][1], v2 = fvert[f][2];
        short xs[3], ys[3];
        long area;

        xs[0] = vsx[v0]; xs[1] = vsx[v1]; xs[2] = vsx[v2];
        ys[0] = vsy[v0]; ys[1] = vsy[v1]; ys[2] = vsy[v2];
        area = (long)(xs[1] - xs[0]) * (ys[2] - ys[0])
             - (long)(ys[1] - ys[0]) * (xs[2] - xs[0]);
        if (area >= 0)
            continue;
#if SMEAR
        smear_tri(scr, xs, ys, face_colour(f));
#else
        fill_poly(scr, xs, ys, 3, face_colour(f));
#endif
    }
#if SMEAR
    smear_end(scr, buf);
#endif
#if GREY
    /* the new box and the old, and a pixel right for the STOPs */
    shadow_copy(draw_scr, box[0] < old[0] ? box[0] : old[0],
                box[1] < old[1] ? box[1] : old[1],
                (box[2] > old[2] ? box[2] : old[2]) + 1,
                box[3] > old[3] ? box[3] : old[3]);
#endif
    paint_ms = (TT_HZ200 - t1) * 5UL;
}

/* ---------- main ---------- */
#if GREY
#  define PROG_NAME "GREYSPHR.TOS"
#else
#  define PROG_NAME "ICOSMESH.TOS"
#endif

int main(void)
{
    static short boxes[2][4] = { { 0, 0, -1, -1 }, { 0, 0, -1, -1 } };
    unsigned char *screens[2];
    tt_state saved;
    int cur = 0, angle_y = 0, angle_x = 0;
    long ssp;

    if (!tt_check(PROG_NAME))
        return 1;
    screens[0] = tt_alloc_screen();
    screens[1] = tt_alloc_screen();
    if (!screens[0] || !screens[1]) {
        (void)Cconws(PROG_NAME ": not enough ST-RAM for two screens.\r\n");
        tt_free_screens();
        return 1;
    }

    ssp = Super(0L);
    tt_save(&saved);
    tt_set_cacr(TT_CACR_ON);
    build_mesh();
    build_palette();
#if GREY
    build_grey();
    shadow = (unsigned long *)(((unsigned long)shadow_room + 15) & ~15UL);
#endif
#if SMEAR
    smear_init(STOP);
#endif
    tt_start_mode(VIDEO_MODE | (SMEAR ? TT_SMEAR : 0) | (GREY ? TT_GREY : 0),
                  screens[1], palette, 256);

    while (1) {
        unsigned char *draw = screens[cur];
        unsigned long tick = TT_HZ200;

        render_frame(draw, cur, boxes[cur], angle_y, angle_x);
#if SMEAR
        smear_box(draw, DIGITS_W, 48);
#else
        tt_clear_box(draw, PLANES, 0, 0, DIGITS_W - 1, 47);
#endif
        tt_draw_ms(draw, VIDEO_MODE, 0, (TT_HZ200 - tick) * 5UL); /* frame */
        tt_draw_ms(draw, VIDEO_MODE, 1, xform_ms);                /* FPU   */
        tt_draw_ms(draw, VIDEO_MODE, 2, paint_ms);                /* fills */

        /* base register latches at the NEXT VBL: point it at the finished
         * buffer BEFORE waiting, so when the wait returns the swap has
         * actually happened and the other buffer is safely off-screen */
        tt_set_screen(draw);
        tt_wait_vbl();
        cur ^= 1;

        angle_y = (angle_y + 2) & 511;
        angle_x = (angle_x + 1) & 511;

        if (Bconstat(2)) {
            if ((Bconin(2) & 0xFF) == 27) break;   /* ESC exits */
        }
    }

    tt_restore(&saved);
    Super((void *)ssp);
    tt_free_screens();
    return 0;
}
