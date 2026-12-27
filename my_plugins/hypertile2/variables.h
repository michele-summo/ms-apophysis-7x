typedef struct
{
    int hypertile2_p, hypertile2_q;

    double pa;
    double r;
    //double hypertile2_real;
	//double hypertile2_real_range;
	//double hypertile2_real_cycle;

	//int hypertile2_integer;
	//int hypertile2_integer_range;
	//int hypertile2_integer_nonzero;

} Variables;

#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

APO_PLUGIN("hypertile2");
APO_VARIABLES(
    VAR_INTEGER_RANGE(hypertile2_p, 3, 0x7fffffff, 3),
    VAR_INTEGER_RANGE(hypertile2_q, 3, 0x7fffffff, 7),
	//VAR_REAL(hypertile2_real, /* default: */ 0.0),
	//VAR_REAL_RANGE(hypertile2_real_range, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	//VAR_REAL_CYCLE(hypertile2_real_cycle, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	
	//VAR_INTEGER(hypertile2_integer, /* default: */ 0),
	//VAR_INTEGER_RANGE(hypertile2_integer_range, /* min: */ -1, /* max: */ 1, /* default: */ 0),
	//VAR_INTEGER_NONZERO(hypertile2_integer_nonzero, /* default: */ 1),
);
