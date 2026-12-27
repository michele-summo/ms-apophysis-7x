typedef struct
{
    int hypertile1_p, hypertile1_q;

    double pa;
    double r;
    //double hypertile1_real;
	//double hypertile1_real_range;
	//double hypertile1_real_cycle;

	//int hypertile1_integer;
	//int hypertile1_integer_range;
	//int hypertile1_integer_nonzero;

} Variables;

#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

APO_PLUGIN("hypertile1");
APO_VARIABLES(
    VAR_INTEGER_RANGE(hypertile1_p, 3, 0x7fffffff, 3),
    VAR_INTEGER_RANGE(hypertile1_q, 3, 0x7fffffff, 7),
	//VAR_REAL(hypertile1_real, /* default: */ 0.0),
	//VAR_REAL_RANGE(hypertile1_real_range, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	//VAR_REAL_CYCLE(hypertile1_real_cycle, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	
	//VAR_INTEGER(hypertile1_integer, /* default: */ 0),
	//VAR_INTEGER_RANGE(hypertile1_integer_range, /* min: */ -1, /* max: */ 1, /* default: */ 0),
	//VAR_INTEGER_NONZERO(hypertile1_integer_nonzero, /* default: */ 1),
);
