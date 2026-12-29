int PluginVarPrepare(Variation* vp) {
    return 1;
}

int PluginVarCalc(Variation* vp) {
    double coeff = fabs(FTz);
    if (coeff != 0.0 && VAR(post_depth_power) != 1.0)
        coeff = exp(log(coeff) * VAR(post_depth_power));

    FPx = VVAR * (FTx + FPx * coeff);
    FPy = VVAR * (FTy + FPy * coeff);
    FPz = VVAR * (FTz + FPz * coeff);
    return 1;
}

/* Random parameters: the values which make sense for this formula */
#ifdef APO_RANDOMIZE
APO_RANDOMIZE
{
    VAR(post_depth_power) = RND(0.3, 3);
    return TRUE;
}
#endif
