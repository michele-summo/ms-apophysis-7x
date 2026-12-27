// Must define this structure before we include apoplugin.h
typedef struct
{
	double sqrvvar;
	int loonie2_sides;
	double loonie2_star;
	double loonie2_circle;
	// ------------------------------
	double sina;
    double cosa;
	double sins;
    double coss;
	double sinc;
    double cosc;
} Variables;

#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

// Set the name of this plugin
APO_PLUGIN("loonie2");

// Define the Variables
APO_VARIABLES(
    VAR_INTEGER_RANGE(loonie2_sides, 1, 50, 4),
    VAR_REAL_RANGE(loonie2_star, -1.0, 1.0, 0.0),
    VAR_REAL_RANGE(loonie2_circle, -1.0, 1.0, 0.0)
);