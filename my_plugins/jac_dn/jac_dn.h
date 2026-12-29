void Jacobi_elliptic(double uu,double emmc,double *sn,double *cn,double *dn)
 {
    // Code is taken from IROIRO++ library,
    // released under CC share-alike license.
    
    // less accurate for faster rendering (still very precise)
    double const CA = 0.0003; // (The accuracy is the square of CA.)
    
    double a,b,c,d,em[13],en[13];
    int bo;
    int l;
    int ii;
    int i;
    // LOGICAL bo
    
    // main
    double emc = emmc;
    double u = uu;
    
    if(emc != 0.0) {
        bo = 0;
        if(emc < 0.0) bo = 1;
        
        if(bo != 0) {
            d = 1.0 - emc;
            emc = - emc/d;
            d = sqrt(d);
            u = d*u;
        }
        a = 1.0;
        *dn = 1.0;
        
        // for(i=0; i<13; i++){ original
        for(i=0; i<8; i++){
            l = i;
            em[i] = a;
            emc = sqrt(emc);
            en[i] = emc;
            c = 0.5*(a + emc);
            if(fabs(a-emc) <= CA*a) goto continued;
            emc = a * emc;
            a = c;
        }
        
        continued:
        u = c*u;
        *sn = sin(u);
        *cn = cos(u);
        
        if(*sn == 0.0) goto continued2;
        
        a = *cn/ *sn;
        c = a * c;
        for(ii=l; ii >= 0; --ii){
            b = em[ii];
            a = c * a;
            c = *dn * c;
            *dn = (en[ii] + a)/(b + a);
            a = c/b;
        }
        
        a = 1.0/sqrt(c*c + 1.0);
        if (*sn < 0.0) (*sn) = -a;
        else *sn = a;
        *cn = c * (*sn);
        
        continued2:
        if(bo != 0) {
            a = *dn;
            *dn = *cn;
            *cn = a;
            *sn = (*sn)/d;
        }
    } else {
        *cn = 1.0/cosh(u);
        *dn = *cn;
        (*sn) = tanh(u);
    }
}

// You must call the argument "vp".
int PluginVarPrepare(Variation* vp)
{
    // Always return TRUE.
    return TRUE;
}

// You must call the argument "vp".
int PluginVarCalc(Variation* vp)
{
    double snx,cnx,dnx;
    double sny,cny,dny;
    double NumX,NumY,Denom;
       
    Jacobi_elliptic(FTx,   VAR(jac_dn_k)   ,&snx,&cnx,&dnx);
    Jacobi_elliptic(FTy, 1.0-VAR(jac_dn_k) ,&sny,&cny,&dny);
    
    NumX = dnx*cny*dny;
    NumY = -cnx*snx*sny*VAR(jac_dn_k);
    Denom = sqr(snx)*sqr(sny)*VAR(jac_dn_k) + sqr(cny);
    Denom = VVAR / (EPS + Denom);
	FPx += Denom * NumX;
	FPy += Denom * NumY;

    return TRUE;
}

/* Random parameters: the values which make sense for this formula */
#ifdef APO_RANDOMIZE
APO_RANDOMIZE
{
    VAR(jac_dn_k) = RND_PM(0.1, 0.95);
    return TRUE;
}
#endif
