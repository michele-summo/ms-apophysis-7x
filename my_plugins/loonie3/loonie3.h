// You must call the argument "vp".
int PluginVarPrepare(Variation* vp)
{
	VAR(sqrvvar) = VVAR * VVAR;

    // Always return TRUE.
    return TRUE;
}

// You must call the argument "vp".
int PluginVarCalc(Variation* vp)
{
	double r2 = 2 * VAR(sqrvvar);
	if (FTx > EPS)
	{
		r2 = sqr((sqr(FTx) + sqr(FTy))/FTx);
	}
    	
	if (r2 < VAR(sqrvvar))
	{
		double r = VVAR * sqrt(VAR(sqrvvar) / r2 - 1.0);
		FPx += r * FTx;
		FPy += r * FTy;
	}
	else
	{
		FPx += VVAR * FTx;
		FPy += VVAR * FTy;
	}

    return TRUE;
}
