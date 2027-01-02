/*
    Apophysis plugin header, portabile (Windows x86/x64, Linux x64).
    Derivato da apoplugin.h / apoplugin_msvc_var.h, (C) 2007 Joel Faber e altri.

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.

    Differenze dagli header originali: gli offset usano offsetof e i puntatori
    non vengono mai convertiti in int, quindi e' corretto anche a 64 bit.
*/
#ifndef _APOPLUGIN_H_
#define _APOPLUGIN_H_

#ifndef _USE_MATH_DEFINES
#define _USE_MATH_DEFINES
#endif
#include <stddef.h>
#include <stdlib.h>
#include <malloc.h>
#include <math.h>
#include <time.h>
#include <string.h>
#include <limits.h>
#include <float.h>
#include <stdbool.h>

#ifdef APO_OWN_LRINT  /* la plugin definisce una propria lrint */
#define lrint apo_lrint
#endif

#ifndef TRUE
#define TRUE (1)
#define FALSE (0)
#endif

#define EPS         1.0e-20
#define M_2PI       6.283185307179586476925286766559
#define M_3PI_4     2.3561944901923449288469825374596
#define M_SQRT3     1.7320508075688772935274463415059
#define M_SQRT3_2   0.86602540378443864676372317075249
#define M_SQRT5     2.2360679774997896964091736687313
#define M_PHI       1.61803398874989484820458683436563
#define M_1_2PI     0.15915494309189533576888376337251

#define MAX(a, b) ((a) > (b) ? (a) : (b))
#define MIN(a, b) ((a) < (b) ? (a) : (b))
#define RANGE(a, b, c) (MAX(a, MIN(b, c)))

#ifdef _WIN32
#define APO_EXPORT __declspec(dllexport)
#else
#define APO_EXPORT __attribute__((visibility("default")))
#endif
#define DLLIMPORT APO_EXPORT

typedef enum { REAL, REAL_CYCLIC, INTEGER, INTEGER_NONZERO } VarType;

typedef struct
{
    const char* name;
    VarType type;
    size_t offset;
    double min, max, def;
} VariableInfo;

#if defined(APO_NOVARIABLES) && !defined(APO_VIRTUALVAR)
typedef struct { char unused; } Variables;
#endif

typedef struct
{
    double vvar;
    double *pFTx, *pFTy, *pFTz;
    double *pFPx, *pFPy, *pFPz;
    double *pColor;
    double a, b, c, d, e, f;
    Variables var;
} Variation;

extern VariableInfo VarInfo[];
static double dummyFTz, dummyFPz, dummyColor;

APO_EXPORT int PluginVarPrepare(Variation* vp);
APO_EXPORT int PluginVarCalc(Variation* vp);
APO_EXPORT int PluginVarGetNrVariables(void);
APO_EXPORT const char* PluginVarGetName(void);

#define APO_FIELD(vp, info) ((void*)((char*)&(vp)->var + (info)->offset))

#define APO_PLUGIN(x) APO_EXPORT const char* PluginVarGetName(void) { return (x); } \
    extern int apo_plugin_dummy_
#ifdef APO_NOVARIABLES
VariableInfo VarInfo[1];
APO_EXPORT int PluginVarGetNrVariables(void) { return 0; }
#else
#define APO_VARIABLES(...) VariableInfo VarInfo[] = {__VA_ARGS__}; \
    APO_EXPORT int PluginVarGetNrVariables(void) { return (int)(sizeof(VarInfo) / sizeof(VariableInfo)); } \
    extern int apo_plugin_dummy_
#endif

#define VAR_DEF(nm, min, max, def, type) { #nm, type, offsetof(Variables, nm), min, max, def }
#define VAR_REAL(nm, def) VAR_DEF(nm, -DBL_MAX, DBL_MAX, def, REAL)
#define VAR_INTEGER(nm, def) VAR_DEF(nm, INT_MIN, INT_MAX, def, INTEGER)
#define VAR_REAL_RANGE(nm, min, max, def) VAR_DEF(nm, min, max, def, REAL)
#define VAR_INTEGER_RANGE(nm, min, max, def) VAR_DEF(nm, min, max, def, INTEGER)
#define VAR_INTEGER_NONZERO(nm, def) VAR_DEF(nm, INT_MIN, INT_MAX, def, INTEGER_NONZERO)
#define VAR_REAL_CYCLE(nm, min, max, def) VAR_DEF(nm, min, max, def, REAL_CYCLIC)

#define FTx (*(vp->pFTx))
#define FTy (*(vp->pFTy))
#define FTz (*(vp->pFTz))
#define FPx (*(vp->pFPx))
#define FPy (*(vp->pFPy))
#define FPz (*(vp->pFPz))
#define TC  (*(vp->pColor))
#define TM(name) (vp->name)
#define VAR(name) (vp->var.name)
#define VVAR (vp->vvar)

static int apo_find_variable(const char* name)
{
    int i, n = PluginVarGetNrVariables();
    for (i = 0; i < n; i++)
        if (strcmp(VarInfo[i].name, name) == 0)
            return i;
    return -1;
}

APO_EXPORT const char* PluginVarGetVariableNameAt(int index)
{
    return (index >= 0 && index < PluginVarGetNrVariables()) ? VarInfo[index].name : "";
}

APO_EXPORT int PluginVarResetVariable(void* ptr, const char* name)
{
    Variation* vp = (Variation*) ptr;
    int i = vp ? apo_find_variable(name) : -1;
    double v;
    if (i < 0) return FALSE;
    /* un valore iniziale fuori intervallo cambierebbe riaprendo il file (falloff_boxpow) */
    v = RANGE(VarInfo[i].min, VarInfo[i].def, VarInfo[i].max);
    if (VarInfo[i].type >= INTEGER) *(int*) APO_FIELD(vp, &VarInfo[i]) = (int) v;
    else *(double*) APO_FIELD(vp, &VarInfo[i]) = v;
    return TRUE;
}

APO_EXPORT int PluginVarGetVariable(void* ptr, const char* name, double* value)
{
    Variation* vp = (Variation*) ptr;
    int i = vp ? apo_find_variable(name) : -1;
    if (i < 0) return FALSE;
    *value = VarInfo[i].type >= INTEGER ? (double) *(int*) APO_FIELD(vp, &VarInfo[i])
                                        : *(double*) APO_FIELD(vp, &VarInfo[i]);
    return TRUE;
}

APO_EXPORT int PluginVarSetVariable(void* ptr, const char* name, double* value)
{
    Variation* vp = (Variation*) ptr;
    int k, i = vp ? apo_find_variable(name) : -1;
    double v = *value, lo, hi;
    if (i < 0) return FALSE;
    lo = VarInfo[i].min; hi = VarInfo[i].max;
    switch (VarInfo[i].type)
    {
    case REAL:
        v = RANGE(lo, v, hi);
        break;
    case REAL_CYCLIC:
        if (v > hi) v = lo + fmod(v - lo, hi - lo);
        else if (v < lo) v = hi - fmod(hi - v, hi - lo);
        break;
    default:
        k = (int) RANGE(lo, floor(v + 0.5), hi);
        if (k == 0 && VarInfo[i].type == INTEGER_NONZERO) k = 1;
        *(int*) APO_FIELD(vp, &VarInfo[i]) = k;
        return TRUE;
    }
    *(double*) APO_FIELD(vp, &VarInfo[i]) = v;
    return TRUE;
}

APO_EXPORT void* PluginVarCreate(void)
{
    int i, n = PluginVarGetNrVariables();
    Variation* vp = (Variation*) calloc(1, sizeof(Variation));
    if (vp)
        for (i = 0; i < n; i++)
            PluginVarResetVariable(vp, VarInfo[i].name);
    return vp;
}

APO_EXPORT int PluginVarDestroy(void** vpp)
{
    if (!vpp || !*vpp) return FALSE;
    free(*vpp);
    *vpp = NULL;
    return TRUE;
}

APO_EXPORT int PluginVarGetArchitecture(void) { return sizeof(void*) == 8 ? 0x40 : 0x20; }

APO_EXPORT int PluginVarInitDC(void* ptr, void* fpx, void* fpy, void* fpz, void* ftx, void* fty, void* ftz,
    void* color, double vvar, double a, double b, double c, double d, double e, double f)
{
    Variation* vp = (Variation*) ptr;
    if (!vp) return FALSE;
    vp->pFPx = (double*) fpx; vp->pFPy = (double*) fpy; vp->pFPz = (double*) fpz;
    vp->pFTx = (double*) ftx; vp->pFTy = (double*) fty; vp->pFTz = (double*) ftz;
    vp->pColor = (double*) color;
    vp->vvar = vvar;
    vp->a = a; vp->b = b; vp->c = c; vp->d = d; vp->e = e; vp->f = f;
    return TRUE;
}

APO_EXPORT int PluginVarInit3D(void* ptr, void* fpx, void* fpy, void* fpz, void* ftx, void* fty, void* ftz, double vvar)
{
    dummyColor = 0;
    return PluginVarInitDC(ptr, fpx, fpy, fpz, ftx, fty, ftz, &dummyColor, vvar, 1, 0, 0, 1, 0, 0);
}

APO_EXPORT int PluginVarInit(void* ptr, void* fpx, void* fpy, void* ftx, void* fty, double vvar)
{
    dummyFTz = dummyFPz = 0;
    return PluginVarInit3D(ptr, fpx, fpy, &dummyFPz, ftx, fty, &dummyFTz, vvar);
}

typedef struct { int isNonZero, isCyclic, isDiscrete; double min, max; } ExportVariableInfo;

APO_EXPORT int PluginVarQueryVariableInfo(int index, void* result)
{
    ExportVariableInfo* info = (ExportVariableInfo*) result;
    if (index < 0 || index >= PluginVarGetNrVariables()) return FALSE;
    info->isNonZero = VarInfo[index].type == INTEGER_NONZERO;
    info->isCyclic = VarInfo[index].type == REAL_CYCLIC;
    info->isDiscrete = VarInfo[index].type >= INTEGER;
    info->min = VarInfo[index].min;
    info->max = VarInfo[index].max;
    return TRUE;
}

static inline void fsincos(double theta, double* s, double* c) { *s = sin(theta); *c = cos(theta); }

static inline void sinhcosh(double theta, double* sh, double* ch)
{
    double e = exp(theta), i = 1.0 / e;
    *sh = (e - i) * 0.5;
    *ch = (e + i) * 0.5;
}

/* Numeri casuali propri di ogni thread (xoroshiro128+). La rand() della libreria C ha un blocco comune
   a tutti i thread, che si aspettano a vicenda; su Windows ha solo 15 bit, uguali in ogni thread. */
#include <stdint.h>

static __thread uint64_t apo_state[2];

static void apo_seed(void)
{
    static unsigned calls;
    uint64_t x = (uint64_t) time(NULL) ^ (uint64_t) (uintptr_t) apo_state ^ (uint64_t) __sync_add_and_fetch(&calls, 1) << 48;
    int i;
    for (i = 0; i < 2; i++)
    {
        uint64_t z = (x += 0x9E3779B97F4A7C15ULL);
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
        z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
        apo_state[i] = z ^ (z >> 31);
    }
    apo_state[1] |= 1;
}

static inline uint64_t apo_next(void)
{
    uint64_t* s = apo_state;
    uint64_t a, b, sum;
    if (__builtin_expect(!s[1] && !s[0], 0)) apo_seed();
    a = s[0]; b = s[1]; sum = a + b;
    b ^= a;
    s[0] = ((a << 24) | (a >> 40)) ^ b ^ (b << 16);
    s[1] = (b << 37) | (b >> 27);
    return sum;
}

static inline int apo_rand(void) { return (int) (apo_next() >> 33); }

#undef RAND_MAX
#define RAND_MAX 0x7fffffff
#define rand apo_rand
#define srand(seed) ((void) (seed))

static inline double random01(void) { return (double) (int) (apo_next() >> 36) / (double) 0xfffffff; }

static inline double sqr(double x) { return x * x; }

/* Where the program lists the variation, both optional and written after APO_PLUGIN:
       APO_GROUP("polar");   one of linear, polar, complex, julia, waves, grids, shapes, blurs, depth, colour
       APO_LEGACY;           the formula of an old version, kept for the flames of then: it has a color of its own
   Without the group the variation is among the others. */
#define APO_GROUP(x) APO_EXPORT const char* PluginVarGetGroup(void) { return (x); } extern int apo_plugin_dummy_
#define APO_LEGACY APO_EXPORT int PluginVarIsLegacy(void) { return TRUE; } extern int apo_plugin_dummy_

/* Random parameters, optional: a plugin which knows sensible values for its formula writes, after its variables,
       APO_RANDOMIZE { VAR(power) = RND_INT(2, 6); VAR(dist) = RND_OR(0.5, 1, RND(0.5, 2)); return TRUE; }
   and the program enables its button. The random numbers come from the program. */
#define APO_RANDOMIZE APO_EXPORT int PluginVarRandomize(Variation* vp, double (*rnd)(void))

static inline double apo_between(double (*rnd)(void), double a, double b) { return floor((a + (b - a) * rnd()) * 1000 + 0.5) / 1000; }
static inline int apo_whole(double (*rnd)(void), int a, int b) { int k = a + (int) floor((b - a + 1) * rnd()); return k > b ? b : k; }

#define RND(a, b) apo_between(rnd, a, b)                    /* a value from a to b, with three decimals */
#define RND_INT(a, b) apo_whole(rnd, a, b)                  /* a whole number from a to b */
#define RND_PM(a, b) ((rnd() < 0.5 ? -1 : 1) * RND(a, b))   /* the same, with one sign or the other */
#define RND_PM_INT(a, b) ((rnd() < 0.5 ? -1 : 1) * RND_INT(a, b))
#define RND_OR(p, x, y) (rnd() < (p) ? (x) : (y))           /* x with probability p, otherwise y */

#endif
