// You must call the argument "vp".
int PluginVarPrepare(Variation* vp)
{
    return 1; // Always return TRUE.
}

// You must call the argument "vp".
int PluginVarCalc(Variation* vp)
{
	double T, r;
	
    T = sqr(FTx) + sqr(FTy) + sqr(FTz) + EPS;
    r = VVAR / T;

	FPx += FTx * r;
	FPy += FTy * r;
	FPz += FTz * r;

    return 1;
}
