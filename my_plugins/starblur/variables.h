typedef struct
{
    int starblur_power;
    double starblur_range;
    double starblur_length, starblur_alpha;
    //double starblur_real;
	//double starblur_real_range;
	//double starblur_real_cycle;

	//int starblur_integer;
	//int starblur_integer_range;
	//int starblur_integer_nonzero;

} Variables;

#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

APO_PLUGIN("starblur");
APO_VARIABLES(
    VAR_INTEGER_NONZERO(starblur_power, 5),
    VAR_REAL(starblur_range, 0.40162283177245455973959534526548),
	//VAR_REAL(starblur_real, /* default: */ 0.0),
	//VAR_REAL_RANGE(starblur_real_range, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	//VAR_REAL_CYCLE(starblur_real_cycle, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	
	//VAR_INTEGER(starblur_integer, /* default: */ 0),
	//VAR_INTEGER_RANGE(starblur_integer_range, /* min: */ -1, /* max: */ 1, /* default: */ 0),
	//VAR_INTEGER_NONZERO(starblur_integer_nonzero, /* default: */ 1),
);
