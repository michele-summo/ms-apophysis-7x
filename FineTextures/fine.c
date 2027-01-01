/*
  Fine textures: the formulas of the transforms, calculated on many points at a time.

  The compiler turns the loops into instructions on two (SSE4.1) or four (AVX2) points. Each operation works on a
  block of points: TX, TY, TZ are the input of the variations, PX, PY, PZ their sum, as FTx and FPx in XForm.pas.
  The operations and their parameters are those of FineTextures.pas. What has no value here (NaN, infinite, or an
  exception of the processor) is calculated again by the ordinary formulas, which decide what to do.

  No library is needed: the objects are linked into the program. To make them again: linux/fine.sh

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
*/
#include <stdint.h>
#include <immintrin.h>

#define BLOCK 256
#define PI 3.14159265358979323846
#define NAN_ __builtin_nan("")
#define INF_ __builtin_inf()
#define I static inline __attribute__((always_inline))
#define JOIN2(a, b) a##b
#define JOIN(a, b) JOIN2(a, b)
#define API(name) JOIN(NAME, name)

typedef union { double d; int64_t i; uint64_t u; } bits;

typedef struct {
  double tx[BLOCK], ty[BLOCK], tz[BLOCK], px[BLOCK], py[BLOCK], pz[BLOCK], c[BLOCK], vc[BLOCK], r[5][BLOCK];
  uint64_t s[4][8];            // random numbers: eight independent xoshiro256+
} block;

typedef struct { int64_t kind; double p[12]; } oper;
typedef struct { double x, y, z, c, o; int32_t g, fill; } point;

/* ---------------------------------------------------------------------------------------- the functions */
// a or b: by bits, otherwise the compiler follows the special cases one by one and no longer sees a loop to turn
I double pick(int64_t yes, double a, double b) { bits A = {a}, B = {b}; int64_t m = -yes; A.i = (A.i & m) | (B.i & ~m); return A.d; }

#define BIG 6755399441055744.0

// beyond the reach of the reduction: no value
I void sincos_(double x, double *s, double *c) {
  bits q; q.d = x * 0.63661977236758134308 + BIG;
  int64_t k = q.i; double n = q.d - BIG;
  double r = ((x - n * 1.57079632673412561417e+00) - n * 6.07710050630396597660e-11) - n * 2.02226624879595063154e-21, z = r * r;
  double a = r + r * z * (-1.66666666666666307295e-1 + z * (8.33333333332211858878e-3 + z * (-1.98412698295895385996e-4
    + z * (2.75573136213857245213e-6 + z * (-2.50507477628578072866e-8 + z * 1.58962301576546568060e-10)))));
  double b = 1 - .5 * z + z * z * (4.16666666666665929218e-2 + z * (-1.38888888888730564116e-3 + z * (2.48015872888517045348e-5
    + z * (-2.75573141792967388112e-7 + z * (2.08757008419747316778e-9 - z * 1.13585365213876817300e-11)))));
  bits A = {a}, B = {b}, S, C; int64_t m = -(k & 1);
  S.i = (A.i & ~m) | (B.i & m); C.i = (B.i & ~m) | (A.i & m);
  S.u ^= (uint64_t)(k & 2) << 62; C.u ^= (uint64_t)((k + 1) & 2) << 62;
  int ok = __builtin_fabs(x) < 1e6;
  *s = pick(ok, S.d, NAN_); *c = pick(ok, C.d, NAN_);
}
I double sin_(double x) { double s, c; sincos_(x, &s, &c); return s; }
I double cos_(double x) { double s, c; sincos_(x, &s, &c); return c; }

I double atan2_(double y, double x) {
  double ax = __builtin_fabs(x), ay = __builtin_fabs(y);
  int h = ay > ax * 2.41421356237309504880, m = ay > ax * .66;
  double p = h ? -ax : m ? ay - ax : ay, q = h ? ay : m ? ay + ax : ax, b = h ? PI / 2 : m ? PI / 4 : 0;
  double t = p / (q + 1e-300), z = t * t;
  double w = z * ((((-8.750608600031904122785e-1 * z - 1.615753718733365076637e1) * z - 7.500855792314704667340e1) * z - 1.228866684490136173410e2) * z - 6.485021904942025371773e1)
    / (((((z + 2.485846490142306297962e1) * z + 1.650270098316988542046e2) * z + 4.328810604912902668951e2) * z + 4.853903996359136964868e2) * z + 1.945506571482613964425e2);
  double r = b + (t + t * w);
  r = x < 0 ? PI - r : r;
  return __builtin_copysign(r, y);
}

I double ln_any(double x) {
  bits u = {x}, k;
  u.u += 0x3ff0000000000000ull - 0x3fe6a09e667f3bcdull;
  k.u = (u.u >> 52) | 0x4330000000000000ull;
  double e = k.d - 4503599627370496.0 - 1023;
  u.u = (u.u & 0xfffffffffffffull) + 0x3fe6a09e667f3bcdull;
  double f = u.d - 1, s = f / (2 + f), z = s * s, w = z * z, h = .5 * f * f;
  double t1 = w * (3.999999999940941908e-01 + w * (2.222219843214978396e-01 + w * 1.531383769920937332e-01));
  double t2 = z * (6.666666666666735130e-01 + w * (2.857142874366239149e-01 + w * (1.818357216161805012e-01 + w * 1.479819860510658591e-01)));
  double r = e * 6.93147180369123816490e-01 - ((h - (s * (h + t1 + t2) + e * 1.90821492927058770002e-10)) - f);
  return r;
}
I double ln_(double x) { return pick((x >= 2.2250738585072014e-308) & (x < INF_), ln_any(x), NAN_); }

I double exp_any(double x) {
  bits q, u; q.d = x * 1.44269504088896338700 + BIG;
  double n = q.d - BIG, r = x - n * 6.93147180369123816490e-01 - n * 1.90821492927058770002e-10, t = r * r;
  double c = r - t * (1.66666666666666019037e-01 + t * (-2.77777777770155933842e-03 + t * (6.61375632143793436117e-05
    + t * (-1.65339022054652515390e-06 + t * 4.13813679705723846039e-08))));
  u.u = (uint64_t)(q.i + 1023) << 52;
  return (1 + (r + r * c / (2 - c))) * u.d;
}
I double exp_(double x) { return pick(__builtin_fabs(x) < 708, exp_any(x), NAN_); }
// x not negative
I double pow_(double x, double y) {
  double l = y * ln_any(x);
  return pick((x >= 2.2250738585072014e-308) & (x < INF_) & (__builtin_fabs(l) < 708), exp_any(l), NAN_);
}
#define sqr(x) ((x) * (x))
#define root(x) __builtin_sqrt(x)
#define floor_(x) __builtin_floor(x)
#define trunc_(x) __builtin_trunc(x)
#define abs_(x) __builtin_fabs(x)

// count rows of numbers from 0 to 1, excluded
I void dice(block *restrict b, int count, int n) {
  for (int k = 0; k < count; k++)
    for (int i = 0; i < n; i += 8)
      for (int j = 0; j < 8; j++) {
        uint64_t s0 = b->s[0][j], s1 = b->s[1][j], s2 = b->s[2][j], s3 = b->s[3][j], t = s1 << 17;
        bits v; v.u = ((s0 + s3) >> 12) | 0x3ff0000000000000ull;
        b->r[k][i + j] = v.d - 1;
        s2 ^= s0; s3 ^= s1; s1 ^= s2; s0 ^= s3; s2 ^= t; s3 = (s3 << 45) | (s3 >> 19);
        b->s[0][j] = s0; b->s[1][j] = s1; b->s[2][j] = s2; b->s[3][j] = s3;
      }
}

/* ---------------------------------------------------------------------------------------- the operations */
#define OP(k) break; case k: _Pragma("GCC ivdep") for (int i = 0; i < n; i++)
#define OPR(k, count) break; case k: dice(b, count, n); _Pragma("GCC ivdep") for (int i = 0; i < n; i++)
#define X b->tx[i]
#define Y b->ty[i]
#define Z b->tz[i]
#define PX b->px[i]
#define PY b->py[i]
#define PZ b->pz[i]
#define R(k) b->r[k][i]
#define GAUSS (R(1) + R(2) + R(3) + R(4) - 2)
#define XYZ double x = X, y = Y, z = Z;
#define XY double x = X, y = Y;
#define ADD(a, b_, c_) { PX += a; PY += b_; PZ += c_; }

// bubbles in cells: bwraps, pre_bwraps, post_bwraps; false outside the bubble
I int wrap(const double *p, double *x, double *y) {
  double cx = (floor_(*x / p[1]) + .5) * p[1], cy = (floor_(*y / p[1]) + .5) * p[1], lx = *x - cx, ly = *y - cy;
  int in = lx * lx + ly * ly <= p[2];
  lx *= p[3]; ly *= p[3];
  double r = p[4] / ((lx * lx + ly * ly) / 4 + 1), s, c;
  lx *= r; ly *= r;
  r = (lx * lx + ly * ly) / p[2];
  sincos_(p[5] * (1 - r) + p[6] * r, &s, &c);
  *x = in ? cx + c * lx + s * ly : *x;
  *y = in ? cy - s * lx + c * ly : *y;
  return in;
}

// the edges of crop, pre_crop, post_crop: p[1..4] the rectangle, p[5..6] the scattering, p[7] zero outside
I void cut(const double *p, double *x, double *y, double r0, double r1) {
  double a = *x, b = *y; int out = (a < p[1]) | (a > p[2]) | (b < p[3]) | (b > p[4]);
  double u = pick(a < p[1], p[1] + r0 * p[5], pick(a > p[2], p[2] - r0 * p[5], a));
  double v = pick(b < p[3], p[3] + r1 * p[6], pick(b > p[4], p[4] - r1 * p[6], b));
  int zero = out & (p[7] != 0);
  *x = pick(zero, 0, u); *y = pick(zero, 0, v);
}

// true if the processor met a division by zero, an overflow or an operation without value
int API(_run)(const oper *ops, int count, block *restrict b, int n) {
  unsigned old = _mm_getcsr();
  _mm_setcsr((old | 0x1f80) & ~0x3fu);
  for (; count > 0; count--, ops++) {
    const double *p = ops->p;
    const double v = p[0];
    switch (ops->kind) {
    default:
    OP(1) { double x = PX, y = PY, c = b->c[i] * p[6] + p[7]; X = p[0] * x + p[2] * y + p[4]; Y = p[1] * x + p[3] * y + p[5]; Z = PZ; PX = 0; PY = 0; PZ = 0; b->c[i] = c; b->vc[i] = c; }
    OP(2) { double x = PX, y = PY; PX = p[0] * x + p[2] * y + p[4]; PY = p[1] * x + p[3] * y + p[5]; }
    OP(3) b->c[i] += p[0] * (b->vc[i] - b->c[i]);
    OP(4) ADD(v * X, v * Y, v * Z)                                                                                          // linear
    OP(5) PZ = 0;                                                                                                           // flatten
    OP(6) ADD(v * sin_(X), v * sin_(Y), v * Z)                                                                              // sinusoidal
    OP(7) { XY double r = v / (x * x + y * y + 1e-300); ADD(x * r, y * r, v * Z) }                                          // spherical
    OP(8) { XY double s, c; sincos_(x * x + y * y, &s, &c); ADD(v * (s * x - c * y), v * (c * x + s * y), v * Z) }          // swirl
    OP(9) { XY double r = v / (root(x * x + y * y) + 1e-300); ADD((x - y) * (x + y) * r, 2 * x * y * r, v * Z) }            // horseshoe
    OP(10) { XY ADD(v / PI * atan2_(x, y), v * (root(x * x + y * y) - 1), v * Z) }                                          // polar
    OP(11) { XY double s, c, r = v / PI * atan2_(x, y); sincos_(PI * root(x * x + y * y), &s, &c); ADD(s * r, c * r, v * Z) }   // disc
    OP(12) { XY double s, c, l = root(x * x + y * y) + 1e-300, r = l + 1e-6; sincos_(r, &s, &c); r = v / r; ADD((y / l + s) * r, (x / l - c) * r, v * Z) }   // spiral
    OP(13) { XY ADD(v * x / (x * x + y * y + 1e-300), v * y, v * Z) }                                                       // hyperbolic
    OP(14) { XY double s, c, l = root(x * x + y * y) + 1e-300; sincos_(l, &s, &c); ADD(v * x / l * c, v * y / l * s, v * Z) }   // square
    OP(15) { XY double r = 2 * v / (root(x * x + y * y) + 1); ADD(r * x, r * y, v * Z) }                                    // eyefish
    OP(16) { XY double r = (x * x + y * y) / 4 + 1, q = v / r; ADD(q * x, q * y, v * (2 / r - 1)) }                         // bubble
    OP(17) { double s, c; sincos_(X, &s, &c); ADD(v * s, v * Y, v * c) }                                                    // cylinder
    OPR(18, 2) { double s, c, r = v * R(1); sincos_(R(0) * 2 * PI, &s, &c); ADD(X * r * c, Y * r * s, v * Z) }              // noise
    OPR(19, 2) { double s, c, r = v * R(1); sincos_(R(0) * 2 * PI, &s, &c); ADD(r * c, r * s, v * Z) }                      // blur
    OPR(20, 5) { double s, c, r = v * GAUSS; sincos_(R(0) * 2 * PI, &s, &c); ADD(r * c, r * s, v * Z) }                     // gaussian_blur
    OPR(21, 5) PZ += v * GAUSS;                                                                                             // zblur
    break; case 22: dice(b, 1, n); for (int i = 0; i < n; i++) b->vc[i] = R(0);                                             // blur3D: vc for a moment
      dice(b, 5, n);
      for (int i = 0; i < n; i++) { double s, c, e, f, r = v * GAUSS; sincos_(R(0) * 2 * PI, &s, &c); sincos_(b->vc[i] * PI, &e, &f); ADD(r * e * c, r * e * s, r * f) b->vc[i] = b->c[i]; }
    OPR(23, 5) { double s, c, r = v * GAUSS; sincos_(R(0) * 2 * PI, &s, &c); X += r * c; Y += r * s; }                      // pre_blur
    OP(24) Z *= v;                                                                                                          // pre_zscale
    OP(25) Z += v;                                                                                                          // pre_ztranslate
    OP(26) { double y = Y, z = Z; Z = p[1] * z - p[0] * y; Y = p[0] * z + p[1] * y; }                                       // pre_rotate_x
    OP(27) { double x = X, z = Z; X = p[1] * x - p[0] * z; Z = p[0] * x + p[1] * z; }                                       // pre_rotate_y
    OP(28) PZ += v * Z;                                                                                                     // zscale
    OP(29) PZ += v;                                                                                                         // ztranslate
    OP(30) { XY PZ += v * root(x * x + y * y); }                                                                            // zcone
    OP(31) { double y = PY, z = PZ; PZ = p[1] * z - p[0] * y; PY = p[0] * z + p[1] * y; }                                   // post_rotate_x
    OP(32) { double x = PX, z = PZ; PX = p[1] * x - p[0] * z; PZ = p[0] * x + p[1] * z; }                                   // post_rotate_y

    // p: amount, power, its absolute value, exponent of the squared radius
    OPR(40, 1) { XY double s, c, r = v * pow_(x * x + y * y, p[3]); sincos_((atan2_(y, x) + 2 * PI * floor_(R(0) * p[2])) / p[1], &s, &c); ADD(r * c, r * s, v * Z) }   // julian
    OPR(41, 1) { XY double s, c, r = v * pow_(x * x + y * y, p[3]), k = floor_(R(0) * p[2]), a = atan2_(y, x);                                // juliascope
      a = k - 2 * floor_(k / 2) != 0 ? -a : a; sincos_((2 * PI * k + a) / p[1], &s, &c); ADD(r * c, r * s, v * Z) }
    OPR(42, 1) { XY double s, c, q = x * x + y * y, r = v * pow_(q, p[3]); sincos_((atan2_(y, x) + 2 * PI * floor_(R(0) * p[2])) / p[1], &s, &c);   // julia3Dz
      ADD(r * c, r * s, r * Z / (root(q) * p[2])) }
    OPR(43, 1) { XY double s, c, z = Z / p[2], q = x * x + y * y, r = v * pow_(q + z * z, p[3]), t = r * root(q);                             // julia3D
      sincos_((atan2_(y, x) + 2 * PI * floor_(R(0) * p[2])) / p[1], &s, &c); ADD(t * c, t * s, r * z) }
    OP(44) { XY ADD(v * (x + p[2] * sin_(y * p[1])), v * (y + p[4] * sin_(x * p[3])), v * Z) }                              // waves2
    OP(45) { XY PZ += v * p[2] * sin_(root(x * x + y * y) * p[1]); }                                                        // waves2, its z
    OP(46) { XY double q = x * x + y * y, a = .5 * atan2_(2 * y, q - 1) + p[3], t = q + 1, f = t + 2 * x, g = t - 2 * x;    // bipolar
      double h = a + PI / 2, k = PI / 2 - a; h = h / PI; k = k / PI;
      a = pick(a > PI / 2, -PI / 2 + (h - trunc_(h)) * PI, pick(a < -PI / 2, PI / 2 - (k - trunc_(k)) * PI, a));
      int ok = (g != 0) & ((f > 0) == (g > 0)) & (f != 0); double d = pick(ok, f, 1) / pick(ok, g, 1); ADD(pick(ok, p[1] * ln_(d), 0), pick(ok, p[2] * a, 0), pick(ok, v * Z, 0)) }
    OP(47) { XY ADD(v * p[1] * ln_(x * x + y * y), v * atan2_(y, x), v * Z) }                                               // log
    OP(48) { XY ADD(v / PI * atan2_(x, y), v / PI * .5 * ln_(x * x + y * y), v * Z) }                                       // polar2
    OP(49) { XY double re = 1 + p[1] * x + p[2] * (x * x - y * y), im = p[1] * y + 2 * p[2] * x * y, r = v / (re * re + im * im);   // curl
      ADD((x * re + y * im) * r, (y * re - x * im) * r, v * Z) }
    OP(50) { XYZ double q = x * x + y * y + z * z, r = v / (q * p[4] + 2 * p[1] * x - 2 * p[2] * y + 2 * p[3] * z + 1);     // curl3D
      ADD(r * (x + p[1] * q), r * (y - p[2] * q), r * (z + p[3] * q)) }
    OP(51) { XY double t = v / root(x * x + y * y + 1); ADD(x * t, y * t, t) }                                              // hemisphere
    OP(52) { XY double e = exp_(x) * .5, f = .25 / e, s, c; sincos_(y, &s, &c); double t = e + f - c; t = t == 0 ? 1e-6 : t; t = v / t; ADD((e - f) * t, s * t, v * Z) }   // foci
    OP(53) { XY double a = atan2_(x, y), t = (a + p[2]) / p[1], s, c; a = t - trunc_(t) > .5 ? a - p[1] / 2 : a + p[1] / 2;    // fan2, fan
      sincos_(a, &s, &c); double r = v * root(x * x + y * y); ADD(r * c, r * s, v * Z) }
    OP(54) { XY double l = root(x * x + y * y), r = v * (2 - p[1] * (trunc_((l / p[1] + 1) / 2) * 2 / l + 1)); ADD(r * x, r * y, v * Z) }   // rings2
    OP(55) { XY double r = v / abs_((x - y) * (x + y) + 1e-6); ADD(x * r, y * r, v * Z) }                                   // cross
    OP(56) { XY double t = x * x + y * y + 1, m = .5 * (root(t + 2 * x) + root(t - 2 * x)), a = x / m, q = 1 - a * a, w = m - 1;   // elliptic
      q = root(q < 0 ? 0 : q); w = root(w < 0 ? 0 : w); w = p[1] * ln_(m + w); ADD(p[1] * atan2_(a, q), y > 0 ? w : -w, v * Z) }
    OP(57) { XY double a = atan2_(y, x), l = .5 * ln_(x * x + y * y), m = v * exp_(p[1] * l - p[2] * a), s, c; sincos_(p[1] * a + p[2] * l, &s, &c); ADD(m * c, m * s, v * Z) }   // escher
    OP(58) { XY double q = x * x + y * y; int in = (q < v * v) & (q != 0); double r = in ? v * root(abs_(v * v / (in ? q : 1) - 1)) : v; ADD(r * x, r * y, v * Z) }   // loonie
    OP(59) { XY double ur = p[1] * x - p[2] * y + p[3], ui = p[1] * y + p[2] * x + p[4], vr = p[5] * x - p[6] * y + p[7], vi = p[5] * y + p[6] * x + p[8], d = vr * vr + vi * vi;   // mobius
      ADD(v * (ur * vr + ui * vi) / d, v * (ui * vr - ur * vi) / d, v * Z) }
    OP(60) { XY double q = x * x + y * y, r = pick(q == 0, 0, pow_(pick(q == 0, 1, q), p[1])), t = atan2_(y, x), f = t - p[2] * floor_(t / p[2]);   // ngon
      f = pick(f > .5 * p[2], f - p[2], f); double a = (p[3] * (1 / cos_(f) - 1) + p[4]) * v * r; ADD(a * x, a * y, v * Z) }
    OP(61) { XY double t = x * x + y * y, r = 1 / (root(t) * (t + p[1])); ADD(x * r, y * r, v * Z) }                        // scry
    OP(62) { XY double a = root(x * x + p[1] * p[1]), c = root(y * y + p[2] * p[2]); ADD(x > 0 ? v * (a - x * p[3]) : -v * (a + x * p[3]), y > 0 ? v * (c - y * p[4]) : -v * (c + y * p[4]), v * Z) }   // separation
    OP(63) { XY ADD(v * (x >= 0 ? x + p[1] : x - p[1]), v * (y >= 0 ? y + p[2] : y - p[2]), v * Z) }                        // splits
    OP(64) { XY double l = root(x * x + y * y), a = atan2_(y, x) + p[3] * l, k = floor_((p[2] * a + PI) / (2 * PI)), s, c;  // wedge
      sincos_(a * p[5] + k * p[1], &s, &c); l = v * (l + p[4]); ADD(l * c, l * s, v * Z) }
    OP(65) { XY ADD(v * (sin_(p[1] * y) - cos_(p[2] * x)), v * (sin_(p[3] * x) - cos_(p[4] * y)), v * Z) }                  // pdj
    OP(66) PX += v * ((2 * floor_(X / p[1]) + 1) * p[1] - X);                                                               // rectangles, one axis each
    OP(67) PY += v * ((2 * floor_(Y / p[1]) + 1) * p[1] - Y);
    OP(68) PX += v * X;
    OP(69) PY += v * Y;
    OP(70) { double x = X - p[1], y = Y + p[2], r = root(x * x + y * y), s, c; int in = r < v;                              // lazysusan
      sincos_(atan2_(y, x) + p[3] + p[4] * (v - r), &s, &c); double q = 1 + p[5] / (r + 1e-6);
      ADD(v * ((in ? r * c : q * x) + p[1]), v * ((in ? r * s : q * y) - p[2]), v * Z) }
    OPR(71, 1) { double z = 1 + p[1] * R(0); ADD(v * ((X - p[2]) * z + p[2]), v * ((Y - p[3]) * z - p[3]), v * Z) }         // blur_zoom
    OPR(72, 5) { XY double g = GAUSS, l = root(x * x + y * y), s, c, k = p[2] * g - 1; sincos_(atan2_(y, x) + p[1] * g, &s, &c); ADD(l * c + k * x, l * s + k * y, v * Z) }   // radial_blur
    OPR(73, 5) { double r = p[2] * GAUSS; ADD(r * X, r * Y, v * Z) }                                                        // radial_blur, only zoom
    OPR(74, 2) ADD(v * p[1] * (floor_(X / p[1]) + p[2] * (R(0) - .5) + .5), v * p[1] * (floor_(Y / p[1]) + p[2] * (R(1) - .5) + .5), v * Z)   // blur_pixelize
    OPR(75, 2) { double x = 2 * R(0) - 1, y = 2 * R(1) - 1, a = abs_(x), c = abs_(y), s, t; int h = a >= c;                 // blur_circle
      double m = h ? (x >= c ? a + y : 5 * a - y) : (y >= a ? 3 * c - x : 7 * c + x), q = h ? a : c; sincos_(PI / 4 * m / q - PI / 4, &s, &t); ADD(v * q * t, v * q * s, v * Z) }
    OP(76) { XY wrap(p, &x, &y); ADD(v * x, v * y, v * Z) }                                                                 // bwraps
    OP(77) { XY int in = wrap(p, &x, &y); X = in ? v * x : x; Y = in ? v * y : y; Z = in ? v * Z : Z; }                     // pre_bwraps
    OP(78) { double x = PX, y = PY; int in = wrap(p, &x, &y); PX = in ? v * x : x; PY = in ? v * y : y; PZ = in ? v * PZ : PZ; }   // post_bwraps
    OPR(79, 2) { XY cut(p, &x, &y, R(0), R(1)); ADD(v * x, v * y, v * Z) }                                                  // crop
    OPR(80, 2) { XY cut(p, &x, &y, R(0), R(1)); X = v * x; Y = v * y; }                                                     // pre_crop
    OPR(81, 2) { double x = PX, y = PY; cut(p, &x, &y, R(0), R(1)); PX = v * x; PY = v * y; }                               // post_crop
    OP(82) { XY double r = v / (x * x + y * y + 10e-6); X = x * r; Y = y * r; Z *= v; }                                     // pre_spherical
    OP(83) { X = v * sin_(X); Y = v * sin_(Y); Z *= v; }                                                                    // pre_sinusoidal
    OP(84) { XY double s, c, r = v / PI * atan2_(x, y); sincos_(PI * root(x * x + y * y), &s, &c); X = s * r; Y = c * r; Z *= v; }   // pre_disc
    OP(85) { double x = PX, y = PY, re = 1 + p[1] * x + p[2] * (x * x - y * y), im = p[1] * y + 2 * p[2] * x * y, r = re * re + im * im; PX = (x * re + y * im) / r; PY = (y * re - x * im) / r; }   // post_curl
    OP(86) { XY double s = sin_(p[1] * x), t = sin_(p[1] * y), dx = x + p[2] * (.5 * p[3] * t + abs_(x) * t), dy = y + p[2] * (.5 * p[3] * s + abs_(y) * s); ADD(v * (x + p[4] * (dx - x)), v * dy, v * Z) }   // auger
    OPR(87, 1) { XY double a = atan2_(y, x), t = (p[2] == 0 ? 1 : R(0) * p[2]) / cos_(p[1] * a) - p[3], s, c; sincos_(a, &s, &c); PX += v * t * c; PY += v * t * s; }   // epispiral

    OP(100) { XY double l = root(x * x + y * y), s, c; sincos_(l * atan2_(x, y), &s, &c); l *= v; ADD(l * s, -l * c, v * Z) }   // heart
    OPR(101, 1) { XY double s, c, r = v * root(root(x * x + y * y)); sincos_(atan2_(x, y) / 2 + (R(0) < .5 ? 0 : PI), &s, &c); ADD(r * c, r * s, v * Z) }   // julia
    OP(102) { XY ADD(v * (x < 0 ? x * 2 : x), v * (y < 0 ? y / 2 : y), v * Z) }                                             // bent
    OP(103) { XY ADD(v * (x + p[1] * sin_(y * p[2])), v * (y + p[3] * sin_(x * p[4])), v * Z) }                             // waves
    OP(104) { XY double s, c, d, e; sincos_(3 * y, &s, &c); sincos_(3 * x, &d, &e); ADD(v * (x + p[1] * sin_(s / c)), v * (y + p[2] * sin_(d / e)), v * Z) }   // popcorn
    OP(105) { double s, c, r = v * exp_(X - 1); sincos_(PI * Y, &s, &c); ADD(c * r, s * r, v * Z) }                         // exponential
    OP(106) { XY double l = root(x * x + y * y) + 1e-300, s = x / l, c = y / l, r = v * pow_(l, s); ADD(r * c, r * s, v * Z) }   // power
    OP(107) { double s, c, e = exp_(Y), f = exp_(-Y); sincos_(X * PI, &s, &c); ADD(v * c * (e + f) / 2, -v * s * (e - f) / 2, v * Z) }   // cosine
    OP(108) { XY double l = root(x * x + y * y) + 1e-300, r = v * (2 * l - p[1] * (trunc_((l / p[1] + 1) / 2) * 2 + l)) / l; ADD(r * y, r * x, v * Z) }   // rings
    OP(109) { double y = Y, z = Z, l = root(y * y + z * z), s, c, e = exp_(l), f = exp_(-l); sincos_(X, &s, &c); int ok = l > 1e-12;   // sinq
      double r = ok ? v * c * (e - f) / 2 / (ok ? l : 1) : v * c; ADD(v * s * (e + f) / 2, r * y, r * z) }
    OP(110) { XY double r = p[1] + p[2] * sin_(p[3] * atan2_(x, y)); ADD(r * x, r * y, v * Z) }                             // blob
    OP(111) { XY double t = p[1] - p[2] * y; t = t == 0 ? 1e-300 : t; ADD(p[3] * x / t, p[4] * y / t, v * Z) }               // perspective
    break;
    }
  }
  int bad = (_mm_getcsr() & 0x0d) != 0;
  _mm_setcsr(old);
  return bad;
}

/* ---------------------------------------------------------------------------------------- the points */

// chooses the next transform of the walkers from first to last - 1 and puts them in order: index, and where each transform starts
void API(_deal)(block *restrict b, const uint8_t *table, uint8_t *restrict last, int first, int end, int *restrict index, int *restrict start, int transforms) {
  for (int i = 0; i <= transforms; i++) start[i] = 0;
  for (int i = first; i < end; i += BLOCK) {
    int n = end - i < BLOCK ? end - i : BLOCK;
    dice(b, 1, n);
    for (int j = 0; j < n; j++) {
      bits v; v.d = b->r[0][j] + 1;
      int t = table[last[i + j] * 1024 + ((v.u >> 42) & 1023)];
      last[i + j] = t; start[t + 1]++;
    }
  }
  for (int i = 0; i < transforms; i++) start[i + 1] += start[i];
  for (int i = first; i < end; i++) index[start[last[i]]++] = i;
  for (int i = transforms; i > 0; i--) start[i] = start[i - 1];
  start[0] = 0;
}

// places: x, y, z, c of the walkers, one after the other, size of each
void API(_take)(block *restrict b, const double *restrict place, int size, const int *restrict index, int n) {
  for (int i = 0; i < n; i++) { const double *q = place + index[i]; b->px[i] = q[0]; b->py[i] = q[size]; b->pz[i] = q[2 * size]; b->c[i] = q[3 * size]; }
  for (int i = n; i & 7; i++) { b->px[i] = b->px[0]; b->py[i] = b->py[0]; b->pz[i] = b->pz[0]; b->c[i] = b->c[0]; }     // the calculation goes by eights
}

// returns how many have no value: they are left as they were, and put first in wrong
int API(_put)(const block *restrict b, double *restrict place, int size, const int *restrict index, int n, int *restrict wrong) {
  int count = 0;
  unsigned old = _mm_getcsr();
  _mm_setcsr((old | 0x1f80) & ~0x3fu);
  for (int i = 0; i < n; i++) {
    double s = (b->px[i] - b->px[i]) + (b->py[i] - b->py[i]) + (b->pz[i] - b->pz[i]) + (b->c[i] - b->c[i]);
    if (!(s == 0)) { wrong[count++] = index[i]; continue; }
    double *q = place + index[i]; q[0] = b->px[i]; q[size] = b->py[i]; q[2 * size] = b->pz[i]; q[3 * size] = b->c[i];
  }
  _mm_setcsr(old);
  return count;
}

// what the camera sees; m: the matrix by columns, the place on z, the perspective. Too far: invisible
void API(_look)(const double *restrict place, int size, const uint8_t *last, const double *opacity, const double *m, point *restrict out, int n) {
  unsigned old = _mm_getcsr();
  _mm_setcsr((old | 0x1f80) & ~0x3fu);
  for (int i = 0; i < n; i++) {
    double x = place[i], y = place[size + i], z = place[2 * size + i] - m[9];
    double a = m[0] * x + m[3] * y + m[6] * z, c = m[1] * x + m[4] * y + m[7] * z, d = m[2] * x + m[5] * y + m[8] * z, r = 1 - m[10] * d;
    a /= r; c /= r;
    int ok = (abs_(a) < 1e100) & (abs_(c) < 1e100) & (abs_(d) < 1e100);
    out[i].x = ok ? a : 1e100; out[i].y = ok ? c : 1e100; out[i].z = ok ? d : 0; out[i].c = place[3 * size + i];
    out[i].o = ok ? opacity[last[i]] : 0; out[i].g = last[i];
  }
  _mm_setcsr(old);
}

/* ---------------------------------------------------------------------------------------- the picture */
typedef struct { int32_t x, y, band, color; } place;

// where the points fall, without those outside and with the share of those of a transparent transform.
// f: cosine and sine of the angle, center x and y, width and height seen, buckets for each unit on x and on y, bands for each row
int API(_place)(const point *restrict in, int n, const double *f, int first, int rows, uint64_t *seed, place *restrict out) {
  enum { PART = 128 };      // little stack: on Windows a larger one needs a function of the compiler
  int count = 0;
  unsigned old = _mm_getcsr();
  _mm_setcsr((old | 0x1f80) & ~0x3fu);
  for (; n > 0; n -= PART, in += PART) {
    int m = n < PART ? n : PART;
    int32_t x[PART], y[PART], c[PART], b[PART], seen[PART];
    for (int i = 0; i < m; i++) {
      double px = in[i].x * f[0] + in[i].y * f[1] + f[2], py = in[i].y * f[0] - in[i].x * f[1] + f[3], q = in[i].c * 255;
      int ok = (px >= 0) & (px <= f[4]) & (py >= 0) & (py <= f[5]);
      px = pick(ok, px, 0); py = __builtin_rint(pick(ok, py, 0) * f[7]) - first;
      ok &= (py >= 0) & (py < rows);
      q = pick(q > 0, pick(q < 255, q, 255), 0);      // some plugins bring the color out of its range
      x[i] = (int)__builtin_rint(px * f[6]); y[i] = (int)pick(ok, py, 0); b[i] = (int)(pick(ok, py, 0) * 16 / f[8]); c[i] = (int)__builtin_rint(q);
      seen[i] = ok;
    }
    for (int i = 0; i < m; i++) {
      int ok = seen[i];
      if (__builtin_expect(in[i].o < 1, 0) && ok) {
        uint64_t s = *seed; s ^= s >> 12; s ^= s << 25; s ^= s >> 27; *seed = s;
        ok = (double)((s * 2685821657736338717ull) >> 11) * (1. / 9007199254740992) < in[i].o;
      }
      out[count].x = x[i]; out[count].y = y[i]; out[count].band = b[i]; out[count].color = c[i];
      count += ok;
    }
  }
  _mm_setcsr(old);
  return count;
}

// those of each band together; end: where each of the 16 ends
void API(_sort)(const place *restrict in, int n, place *restrict out, int *restrict end) {
  int at[17] = {0};
  for (int i = 0; i < n; i++) at[in[i].band + 1]++;
  for (int i = 0; i < 16; i++) at[i + 1] += at[i];
  for (int i = 0; i < n; i++) out[at[in[i].band]++] = in[i];
  for (int i = 0; i < 16; i++) end[i] = at[i];
}

// colors: red, green, blue and 1. The buckets are too many for the cache: they are asked for in advance, also those after n, up to more
void API(_add)(double *const *rows, const place *in, int n, int more, const double *colors) {
  enum { AHEAD = 24 };
  for (int i = 0; i < n; i++) {
    if (i + AHEAD < more) __builtin_prefetch(rows[in[i + AHEAD].y] + 4 * in[i + AHEAD].x, 1);
    double *b = rows[in[i].y] + 4 * in[i].x; const double *c = colors + 4 * in[i].color;
    for (int k = 0; k < 4; k++) b[k] += c[k];
  }
}
