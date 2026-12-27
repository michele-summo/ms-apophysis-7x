typedef struct
{
	double ms_ngon_grid_n;
	double ms_ngon_grid_size;
	double ms_ngon_grid_rot;
	double ms_ngon_grid_rotk;
	
    //double ms_ngon_grid_real;
	//double ms_ngon_grid_real_range;
	//double ms_ngon_grid_real_cycle;

	//int ms_ngon_grid_integer;
	//int ms_ngon_grid_integer_range;
	//int ms_ngon_grid_integer_nonzero;

} Variables;

#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

APO_PLUGIN("ms_ngon_grid");
APO_VARIABLES(
	VAR_REAL(ms_ngon_grid_n, /* default: */ 5.0),
	VAR_REAL(ms_ngon_grid_size, /* default: */ 1.0),
	VAR_REAL(ms_ngon_grid_rot, /* default: */ 0.0),
	VAR_REAL(ms_ngon_grid_rotk, /* default: */ 0.0),
	//VAR_REAL(ms_ngon_grid_real, /* default: */ 0.0),
	//VAR_REAL_RANGE(ms_ngon_grid_real_range, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	//VAR_REAL_CYCLE(ms_ngon_grid_real_cycle, /* min: */ -1.0, /* max: */ 1.0, /* default: */ 0.0),
	
	//VAR_INTEGER(ms_ngon_grid_integer, /* default: */ 0),
	//VAR_INTEGER_RANGE(ms_ngon_grid_integer_range, /* min: */ -1, /* max: */ 1, /* default: */ 0),
	//VAR_INTEGER_NONZERO(ms_ngon_grid_integer_nonzero, /* default: */ 1),
	
);
