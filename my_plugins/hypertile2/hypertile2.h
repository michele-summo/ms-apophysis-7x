/*
    Apophysis Plugin: hypertile2

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program; if not, write to the Free Software
    Foundation, Inc., 675 Mass Ave, Cambridge, MA 02139, USA.
*/

// You must call the argument "vp".
int PluginVarPrepare(Variation* vp)
{
    VAR(pa) = 2*M_PI / VAR(hypertile2_p);

    double r2 = 1 - (cos(2*M_PI/VAR(hypertile2_p)) - 1) /
        (cos(2*M_PI/VAR(hypertile2_p)) + cos(2*M_PI/VAR(hypertile2_q)));
    if(r2 > 0)
        VAR(r) = 1 / sqrt(r2);
    else
        VAR(r) = 1.0;

    // Always return TRUE.
    return TRUE;
}

// You must call the argument "vp".
int PluginVarCalc(Variation* vp)
{
    double a = FTx + VAR(r),
           b = FTy;

    double c = VAR(r)*FTx + 1,
           d = VAR(r)*FTy;

    double x = (a*c + b*d),
           y = (b*c - a*d);

    double vr = VVAR / (sqr(c) + sqr(d));

    double sina, cosa;
    fsincos(rand() * VAR(pa), &sina, &cosa);

    FPx += vr * (x*cosa + y*sina);
    FPy += vr * (y*cosa - x*sina);

    return TRUE;
}

/* Random parameters: the values which make sense for this formula */
#ifdef APO_RANDOMIZE
APO_RANDOMIZE
{
    // only where the polygons close in the hyperbolic plane: 1/p + 1/q < 1/2
    VAR(hypertile2_p) = RND_INT(3, 8); VAR(hypertile2_q) = 2 * VAR(hypertile2_p) / (VAR(hypertile2_p) - 2) + 1 + RND_INT(0, 4);
    return TRUE;
}
#endif
