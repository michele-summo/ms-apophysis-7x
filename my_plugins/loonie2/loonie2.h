// You must call the argument "vp".
int PluginVarPrepare(Variation* vp)
{
	VAR(sqrvvar) = VVAR * VVAR;
    fsincos(M_2PI/VAR(loonie2_sides), & VAR(sina), & VAR(cosa));
    fsincos(-M_PI_2*VAR(loonie2_star), & VAR(sins), & VAR(coss));
    fsincos(M_PI_2*VAR(loonie2_circle), & VAR(sinc), & VAR(cosc));
    // Always return TRUE.
    return TRUE;
}

// You must call the argument "vp".
int PluginVarCalc(Variation* vp)
{
    double xrt = FTx, yrt = FTy, swp;
    // r2 = xrt; // normal
    double r2 = xrt*VAR(coss) + fabs(yrt)*VAR(sins); // +star
    double circle = sqrt(sqr(xrt)+sqr(yrt));
    
    int i;
    

    for (i=0; i < VAR(loonie2_sides)-1; i++) {
        // rotate around to get the the sides!!! :D
        swp = xrt * VAR(cosa) - yrt * VAR(sina);
        yrt = xrt * VAR(sina) + yrt * VAR(cosa);
        xrt = swp;
        
        // r2 = MAX(r2, xrt); // normal
        r2 = MAX(r2, xrt*VAR(coss) + fabs(yrt)*VAR(sins)); // +star
    }
    r2 = r2*VAR(cosc) + circle*VAR(sinc); // +circle
    if (i > 1) {
          r2 = sqr(r2); // we want it squared, for the pretty effect
    } else {
          r2 = fabs(r2)*r2; // 2-faces effect JUST FOR i=1
    }
    
	if ( r2>0 && (r2 < VAR(sqrvvar)) )
	{
		double r = VVAR * sqrt(fabs(VAR(sqrvvar) / r2 - 1.0));
		FPx += r * FTx;
		FPy += r * FTy;
	}
	else if ( r2<0 ) // 2-faces effect JUST FOR i=1
	{
		double r = VVAR / sqrt(fabs(VAR(sqrvvar) / r2) - 1.0);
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

/* Random parameters: the values which make sense for this formula */
#ifdef APO_RANDOMIZE
APO_RANDOMIZE
{
    VAR(loonie2_sides) = RND_INT(3, 8); VAR(loonie2_star) = RND_OR(0.4, 0, RND(-0.6, 0.6)); VAR(loonie2_circle) = RND_OR(0.4, 0, RND(0, 0.8));
    return TRUE;
}
#endif
