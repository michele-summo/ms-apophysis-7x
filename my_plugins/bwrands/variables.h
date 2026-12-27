// Must define this structure before we include apoplugin.h
typedef struct
{
	double bwrands_cellsize;
	double bwrands_space;
	double bwrands_gain;
	double bwrands_inner_twist;
	double bwrands_outer_twist;
	int bwrands_seed;
	double bwrands_rrot;
	double bwrands_rmin;
	double bwrands_loonie_chance;
	double bwrands_petals_chance;
	int bwrands_minpetals;
	int bwrands_maxpetals;
    int petx;
    int pety;
    double g2;
    double g1;
	double r2;
	double rfactor;
} Variables;

//#define APO_NOVARIABLES
#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif
#define SGN(a) (0 < a) - (a < 0)
#define ABS2(a)    ((a) * SGN(a))

// Set the name of this plugin
APO_PLUGIN("bwrands");

// Define the Variables
APO_VARIABLES(
    VAR_REAL(bwrands_cellsize, 1.0),
    VAR_REAL(bwrands_space, 0.0),
    VAR_REAL(bwrands_gain, 1.25),
    VAR_REAL(bwrands_inner_twist, 0.0),
    VAR_REAL(bwrands_outer_twist, 0.0),
    VAR_INTEGER(bwrands_seed, 3210),
    VAR_REAL_CYCLE(bwrands_rrot, 0.0, 1.0, 1.0),
    VAR_REAL_CYCLE(bwrands_rmin, 0.0, 1.0, 0.25),
    VAR_REAL_CYCLE(bwrands_loonie_chance, 0.0, 1.0, 0.5),
    VAR_REAL_CYCLE(bwrands_petals_chance, 0.0, 1.0, 0.5),
    VAR_INTEGER_RANGE(bwrands_minpetals, 1, 1000, 3),
    VAR_INTEGER_RANGE(bwrands_maxpetals, 1, 1000, 20)
);

