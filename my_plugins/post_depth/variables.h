typedef struct
{
	double post_depth_power;
    //double post_depth_real;
	//double post_depth_real_range;
	//double post_depth_real_cycle;

	//int post_depth_integer;
	//int post_depth_integer_range;
	//int post_depth_integer_nonzero;

} Variables;

#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

APO_PLUGIN("post_depth");
APO_VARIABLES(
	VAR_REAL(post_depth_power, 1.0),
	//VAR_REAL(post_depth_real, /* default: */ 0.0),
	//VAR_REAL_RANGE(post_depth_real_range, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	//VAR_REAL_CYCLE(post_depth_real_cycle, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	
	//VAR_INTEGER(post_depth_integer, /* default: */ 0),
	//VAR_INTEGER_RANGE(post_depth_integer_range, /* min: */ -1, /* max: */ 1, /* default: */ 0),
	//VAR_INTEGER_NONZERO(post_depth_integer_nonzero, /* default: */ 1),
);
