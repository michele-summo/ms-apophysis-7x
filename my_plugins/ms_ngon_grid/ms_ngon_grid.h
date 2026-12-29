/*
    Apophysis Plugin: ms_ngon_grid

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

int PluginVarPrepare(Variation* vp)
{
    return 1;
}

int PluginVarCalc(Variation* vp)
{
	double sz = VAR(ms_ngon_grid_size);
	double r = VAR(ms_ngon_grid_rot);
	double rk = VAR(ms_ngon_grid_rotk);
	double n = VAR(ms_ngon_grid_n);
	if (sz != 0.0 && n != 0.0) {
		double a_sz = 2 * sz;
		if (n < -3.0 || n > 3.0) {
			a_sz = sz / cos(M_PI/n);
		}
		double ns;
		double nc;
		double t = atan2(FTy, FTx);
		//double nt = M_2PI*floor(t*n*M_1_2PI + 0.5)/n;
		//calcolo orientamento n*0.25 - 0.5 
		double rc = 0.5 + 0.5 * cos(M_PI * n);
		rk += 1.0 - rc/n;
		r += 0.5 + rc * 0.5 - n * 0.25;
		double nt =  rk * M_PI + M_2PI*floor(t*n*M_1_2PI + r)/n;
		fsincos(nt, &ns, &nc);
		FPx += VVAR * (FTx + nc * a_sz);
		FPy += VVAR * (FTy + ns * a_sz);
	} else {
		FPx += VVAR * FTx;
		FPy += VVAR * FTy;
	}
	return 1;
}

/* Random parameters: the values which make sense for this formula */
#ifdef APO_RANDOMIZE
APO_RANDOMIZE
{
    VAR(ms_ngon_grid_n) = RND_INT(3, 8); VAR(ms_ngon_grid_size) = RND(0.4, 1.2); VAR(ms_ngon_grid_rot) = RND_OR(0.6, 0, RND(-0.5, 0.5)); VAR(ms_ngon_grid_rotk) = RND_OR(0.6, 0, RND(-0.5, 0.5));
    return TRUE;
}
#endif
