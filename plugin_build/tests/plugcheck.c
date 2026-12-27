/* Prova dei plugin su Windows (o Wine): li carica e, se c'e' una seconda cartella, confronta i risultati.
   plugcheck cartella [cartella_di_riferimento] [indice_iniziale]
   A 64 bit la memoria va tenuta sotto i 2 GB (vedi build.sh): alcuni DLL originali troncano i puntatori a 32 bit.
   Righe: "OK nome", "STAT nome ..." (casuale, medie uguali), "DIFF nome ...", "ERR nome ...". Una riga "@ n nome" precede ogni plugin. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
typedef struct {
    HMODULE h;
    const char* (*name)(void); int (*nvars)(void); const char* (*varname)(int);
    void* (*create)(void); int (*destroy)(void**);
    int (*init)(void*, void*, void*, void*, void*, double);
    int (*init3)(void*, void*, void*, void*, void*, void*, void*, double);
    int (*initdc)(void*, void*, void*, void*, void*, void*, void*, void*, double, double, double, double, double, double, double);
    int (*prepare)(void*); int (*calc)(void*);
    int (*get)(void*, const char*, double*); int (*set)(void*, const char*, double*);
} Plug;
#define N 1681
static double out[2][N][4];
static int load(Plug* p, const char* dir, const char* file)
{
    char path[MAX_PATH]; snprintf(path, sizeof path, "%s\\%s", dir, file);
    memset(p, 0, sizeof *p);
    if (!(p->h = LoadLibraryA(path))) return -(int) GetLastError();
#define G(f, n) *(FARPROC*) &p->f = GetProcAddress(p->h, n)
    G(name, "PluginVarGetName"); G(nvars, "PluginVarGetNrVariables"); G(varname, "PluginVarGetVariableNameAt");
    G(create, "PluginVarCreate"); G(destroy, "PluginVarDestroy"); G(init, "PluginVarInit"); G(init3, "PluginVarInit3D");
    G(initdc, "PluginVarInitDC"); G(prepare, "PluginVarPrepare"); G(calc, "PluginVarCalc");
    G(get, "PluginVarGetVariable"); G(set, "PluginVarSetVariable");
    return p->name && p->nvars && p->create && p->init && p->prepare && p->calc && p->get && p->set;
}
static void run(Plug* p, int k, Plug* like)
{
    double fx = 0, fy = 0, fz = 0, tx = 0, ty = 0, tz = 0, col = .5; int i, j, n = 0; void* v = p->create();
    if (like) { /* stessi parametri del riferimento, anche se i valori predefiniti fossero diversi */
        void* w = like->create();
        for (i = 0; i < like->nvars(); i++) { double d = 0; const char* s = like->varname(i); if (like->get(w, s, &d)) p->set(v, s, &d); }
    }
    if (p->initdc) p->initdc(v, &fx, &fy, &fz, &tx, &ty, &tz, &col, .8, 1, 0, 0, 1, 0, 0);
    else if (p->init3) p->init3(v, &fx, &fy, &fz, &tx, &ty, &tz, .8);
    else p->init(v, &fx, &fy, &tx, &ty, .8);
    srand(1); p->prepare(v);
    for (i = -20; i <= 20; i++) for (j = -20; j <= 20; j++, n++) {
        tx = i / 10. + .013; ty = j / 10. - .017; tz = .05; fx = .1; fy = -.2; fz = .03; col = .5;
        p->calc(v);
        out[k][n][0] = fx + tx * 1e-3; out[k][n][1] = fy + ty * 1e-3; out[k][n][2] = fz + tz * 1e-3; out[k][n][3] = col;
    }
}
/* Per i plugin che usano numeri casuali: media di molte prove su 60 punti, tolleranza 5 errori standard. */
static int stat_diff(Plug* p, Plug* ref, double* worst)
{
    enum { P = 60, M = 1500 }; static double s[2][P][8]; Plug* q[2]; int k, i, m, c, bad = 0; q[0] = p; q[1] = ref; *worst = 0; memset(s, 0, sizeof s);
    for (k = 0; k < 2; k++) {
        double fx = 0, fy = 0, fz = 0, tx = 0, ty = 0, tz = 0, col = .5, d; void* v = q[k]->create(); void* w = ref->create();
        for (i = 0; i < ref->nvars(); i++) if (ref->get(w, ref->varname(i), &d)) q[k]->set(v, ref->varname(i), &d);
        if (q[k]->initdc) q[k]->initdc(v, &fx, &fy, &fz, &tx, &ty, &tz, &col, .8, 1, 0, 0, 1, 0, 0);
        else if (q[k]->init3) q[k]->init3(v, &fx, &fy, &fz, &tx, &ty, &tz, .8);
        else q[k]->init(v, &fx, &fy, &tx, &ty, .8);
        q[k]->prepare(v);
        for (i = 0; i < P; i++) for (m = 0; m < M; m++) {
            double o[4]; tx = -1.7 + 3.4 * i / P; ty = 1.3 * sin(i * 2.1); tz = .05; fx = .1; fy = -.2; fz = .03; col = .5;
            q[k]->calc(v); o[0] = fx + tx * 1e-3; o[1] = fy + ty * 1e-3; o[2] = fz + tz * 1e-3; o[3] = col;
            for (c = 0; c < 4; c++) { double x = isfinite(o[c]) ? atan(o[c]) : 0; s[k][i][c] += x / M; s[k][i][c + 4] += x * x / M; }
        }
    }
    for (i = 0; i < P; i++) for (c = 0; c < 4; c++) {
        double v0 = s[0][i][c + 4] - s[0][i][c] * s[0][i][c], v1 = s[1][i][c + 4] - s[1][i][c] * s[1][i][c];
        double se = sqrt((fmax(v0, 0) + fmax(v1, 0)) / M) + 1e-7, z = fabs(s[0][i][c] - s[1][i][c]) / se;
        if (z > *worst) *worst = z; if (z > 5) bad++;
    }
    return bad;
}
int main(int ac, char** av)
{
    WIN32_FIND_DATAA f; char pat[MAX_PATH]; static char files[1024][64]; int n = 0, i, k, start = ac > 3 ? atoi(av[3]) : 0; HANDLE h;
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX);
    snprintf(pat, sizeof pat, "%s\\*.dll", av[1]);
    if ((h = FindFirstFileA(pat, &f)) == INVALID_HANDLE_VALUE) return 2;
    do { snprintf(files[n++], 64, "%s", f.cFileName); } while (FindNextFileA(h, &f) && n < 1024);
    qsort(files, n, 64, (int (*)(const void*, const void*)) strcmp);
    for (i = start; i < n; i++) {
        Plug a, b; int r, bad = 0, fin = 0, vars = 0; double m = 0;
        printf("@ %d %s\n", i, files[i]); fflush(stdout);
        if ((r = load(&a, av[1], files[i])) != 1) { printf("ERR %s caricamento %d\n", files[i], r); continue; }
        if (ac < 3 || !strcmp(av[2], "-")) {
            run(&a, 0, NULL);
            for (k = 0; k < N; k++) fin += isfinite(out[0][k][0]) && isfinite(out[0][k][1]);
            printf(fin > N / 2 ? "OK %s\n" : "ERR %s finiti %d\n", files[i], fin); continue;
        }
        if ((r = load(&b, av[2], files[i])) != 1) { printf("ERR %s riferimento %d\n", files[i], r); continue; }
        if (strcmp(a.name(), b.name())) printf("DIFF %s nome %s / %s\n", files[i], a.name(), b.name());
        if (a.nvars() != b.nvars()) { printf("DIFF %s parametri %d / %d\n", files[i], a.nvars(), b.nvars()); vars = 1; }
        else for (k = 0; k < a.nvars(); k++) if (strcmp(a.varname(k), b.varname(k))) { printf("DIFF %s parametro %s / %s\n", files[i], a.varname(k), b.varname(k)); vars = 1; }
        run(&b, 1, NULL); run(&a, 0, &b);
        for (k = 0; k < N; k++) { int c, d = 0; for (c = 0; c < 4; c++) {
            double x = out[0][k][c], y = out[1][k][c], e;
            if (isfinite(x) != isfinite(y)) { d = 1; continue; }
            if (!isfinite(x)) continue;
            e = fabs(x - y) / fmax(1, fabs(y)); if (e > m) m = e; if (e > 1e-6) d = 1; } bad += d; }
        if (bad) { /* casuale? due esecuzioni del riferimento con semi diversi non coincidono */
            double z; int same = 1; memcpy(out[0], out[1], sizeof out[0]); rand(); run(&b, 1, NULL); same = !memcmp(out[0], out[1], sizeof out[0]);
            { int s2 = stat_diff(&a, &b, &z); printf("%s %s %s punti %d/%d max %.3g; medie diverse %d/240, z max %.1f\n", s2 ? "DIFF" : "STAT", files[i], same ? "" : "casuale", bad, N, m, s2, z); }
        } else if (!vars) printf("OK %s\n", files[i]);
    }
    printf("FINE %d\n", n); return 0;
}
