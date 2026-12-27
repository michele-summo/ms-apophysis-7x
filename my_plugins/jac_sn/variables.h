// Must define this structure before we include apoplugin.h
typedef struct
{
	double jac_sn_k;
} Variables;

#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

// Set the name of this plugin
APO_PLUGIN("jac_sn");

// Define the Variables
APO_VARIABLES(
    VAR_REAL_RANGE(jac_sn_k, -1.0, 1.0, 0.5)
);

