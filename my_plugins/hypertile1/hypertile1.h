/*
    Apophysis Plugin: hypertile1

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
    VAR(pa) = 2*M_PI / VAR(hypertile1_p);

    double r2 = 1 - (cos(2*M_PI/VAR(hypertile1_p)) - 1) /
        (cos(2*M_PI/VAR(hypertile1_p)) + cos(2*M_PI/VAR(hypertile1_q)));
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
    double sina, cosa;
    fsincos(rand() * VAR(pa), &sina, &cosa);

    double re = VAR(r) * cosa,
           im = VAR(r) * sina;

    double a = FTx + re,
           b = FTy - im;

    double c = re*FTx - im*FTy + 1,
           d = re*FTy + im*FTx;

    double vr = VVAR / (sqr(c) + sqr(d));

    FPx += vr * (a*c + b*d);
    FPy += vr * (b*c - a*d);

    return TRUE;
}

/* Random parameters: the values which make sense for this formula */
#ifdef APO_RANDOMIZE
APO_RANDOMIZE
{
    // only where the polygons close in the hyperbolic plane: 1/p + 1/q < 1/2
    VAR(hypertile1_p) = RND_INT(3, 8); VAR(hypertile1_q) = 2 * VAR(hypertile1_p) / (VAR(hypertile1_p) - 2) + 1 + RND_INT(0, 4);
    return TRUE;
}
#endif
