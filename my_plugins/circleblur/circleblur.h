int PluginVarPrepare(Variation* vp)
{
    return 1;
}

int PluginVarCalc(Variation* vp)
{
    const double rad = sqrt(random01());
    
    double s, c;
    fsincos(random01() * M_2PI, &s, &c);
    
    FPx += VVAR * c * rad;
    FPy += VVAR * s * rad;
    return 1;
}
