/*
    Apophysis Plugin: sineblur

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

int PluginVarPrepare(Variation* vp) {
    if (VAR(sineblur_power) < 0) VAR(sineblur_power) = 0.0;
	return 1;
}

int PluginVarCalc(Variation* vp) {
    double ang = random01() * M_2PI, r = VVAR * (VAR(sineblur_power) == 1.0 ? acos(random01() * 2 - 1) / M_PI : acos(exp(log(random01()) * VAR(sineblur_power)) * 2 - 1) / M_PI);
    double s, c;
    fsincos(ang, &s, &c);
    FPx += r * c;
    FPy += r * s;
    return 1;
}

/* Random parameters: the values which make sense for this formula */
#ifdef APO_RANDOMIZE
APO_RANDOMIZE
{
    VAR(sineblur_power) = RND(0.2, 3);
    return TRUE;
}
#endif
