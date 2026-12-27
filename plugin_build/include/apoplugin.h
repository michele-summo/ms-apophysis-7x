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

static inline double random01(void)
{
    return ((rand() ^ (rand() << 15)) & 0xfffffff) / (double) 0xfffffff;
}

static inline double sqr(double x) { return x * x; }

#endif
