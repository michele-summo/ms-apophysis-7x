typedef struct
{
	double sineblur_power;
    //double sineblur_real;
	//double sineblur_real_range;
	//double sineblur_real_cycle;

	//int sineblur_integer;
	//int sineblur_integer_range;
	//int sineblur_integer_nonzero;

} Variables;

#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

APO_PLUGIN("sineblur");
APO_VARIABLES(
	VAR_REAL(sineblur_power, 1.0),
	//VAR_REAL(sineblur_real, /* default: */ 0.0),
	//VAR_REAL_RANGE(sineblur_real_range, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	//VAR_REAL_CYCLE(sineblur_real_cycle, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	
	//VAR_INTEGER(sineblur_integer, /* default: */ 0),
	//VAR_INTEGER_RANGE(sineblur_integer_range, /* min: */ -1, /* max: */ 1, /* default: */ 0),
	//VAR_INTEGER_NONZERO(sineblur_integer_nonzero, /* default: */ 1),
);
