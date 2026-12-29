/*
    Apophysis Plugin: ms_starblur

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
double safe_asin(double x) {
	if (-1.0 < x && x < 1.0) {
		return asin(x);
	}
	if (x < 0.0) {
		return -M_PI / 2;
	}
	return M_PI / 2;
}


int PluginVarPrepare(Variation* vp) {
	if (VAR(ms_starblur_power) == 0) return 1;
    VAR(ms_starblur_alpha) = M_PI / VAR(ms_starblur_power);
	VAR(ms_starblur_range_t) = VAR(ms_starblur_range) + 1.0/cos(VAR(ms_starblur_alpha));
	//VAR(ms_starblur_range_t) = VAR(ms_starblur_range);
    VAR(ms_starblur_length) = sqrt(1.0 + sqr(VAR(ms_starblur_range_t)) - 2.0 * VAR(ms_starblur_range_t) * cos(VAR(ms_starblur_alpha)));
	VAR(ms_starblur_alpha) = safe_asin(sin(VAR(ms_starblur_alpha)) * VAR(ms_starblur_range_t) / VAR(ms_starblur_length));
    return 1;
}

int PluginVarCalc(Variation* vp) {
	if (VAR(ms_starblur_power) == 0) return 1;
    double f = random01() * VAR(ms_starblur_power) * 2.0;
    double angle = trunc(f);
	long angle_long = (long) angle;
    f = f - angle;
    double x = f * VAR(ms_starblur_length);
    double z = sqrt(1.0 + sqr(x) - 2.0 * x * cos(VAR(ms_starblur_alpha)));
	angle = M_2PI / VAR(ms_starblur_power) * (angle_long / 2L);
    if (angle_long % 2L)
        angle += safe_asin(sin(VAR(ms_starblur_alpha)) * x / z);
    else
        angle -= safe_asin(sin(VAR(ms_starblur_alpha)) * x / z);
    z = z * sqrt(random01()) * VAR(ms_starblur_size);

    double s, c;
    fsincos(angle, &s, &c);

    FPx += VVAR * z * c;
    FPy += VVAR * z * s;
    return 1;
}

/* Random parameters: the values which make sense for this formula */
#ifdef APO_RANDOMIZE
APO_RANDOMIZE
{
    VAR(ms_starblur_power) = RND_INT(3, 9); VAR(ms_starblur_size) = RND(0.4, 1.2); VAR(ms_starblur_range) = RND(-0.6, 1);
    return TRUE;
}
#endif
