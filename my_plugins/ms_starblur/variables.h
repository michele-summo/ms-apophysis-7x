typedef struct
{
    double ms_starblur_power;
    double ms_starblur_range, ms_starblur_size;
    double ms_starblur_length, ms_starblur_alpha, ms_starblur_range_t;
    //double ms_starblur_real;
	//double ms_starblur_real_range;
	//double ms_starblur_real_cycle;

	//int ms_starblur_integer;
	//int ms_starblur_integer_range;
	//int ms_starblur_integer_nonzero;

} Variables;

#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

APO_PLUGIN("ms_starblur");
APO_VARIABLES(
    VAR_REAL(ms_starblur_power, 5.0),
    VAR_REAL(ms_starblur_size, 1.0),
	VAR_REAL(ms_starblur_range, 0.0),
	//VAR_REAL(ms_starblur_real, /* default: */ 0.0),
	//VAR_REAL_RANGE(ms_starblur_real_range, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	//VAR_REAL_CYCLE(ms_starblur_real_cycle, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	
	//VAR_INTEGER(ms_starblur_integer, /* default: */ 0),
	//VAR_INTEGER_RANGE(ms_starblur_integer_range, /* min: */ -1, /* max: */ 1, /* default: */ 0),
	//VAR_INTEGER_NONZERO(ms_starblur_integer_nonzero, /* default: */ 1),
);
