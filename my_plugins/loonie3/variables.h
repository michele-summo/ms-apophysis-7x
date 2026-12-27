typedef struct
{
	double sqrvvar;
} Variables;

#define APO_VIRTUALVAR
#define APO_NOVARIABLES
#ifdef _APOMSVC
	#include "apoplugin_msvc.h"
#else
	#include "apoplugin.h"
#endif

// Set the name of this plugin
APO_PLUGIN("loonie3");
