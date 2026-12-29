/*
    Apophysis Plugin: starblur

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
    VAR(starblur_alpha) = M_PI / VAR(starblur_power);
    VAR(starblur_length) = sqrt(1 + sqr(VAR(starblur_range)) - 2 * VAR(starblur_range) * cos(VAR(starblur_alpha)));
    VAR(starblur_alpha) = asin(sin(VAR(starblur_alpha)) * VAR(starblur_range) / VAR(starblur_length));
    return 1;
}

int PluginVarCalc(Variation* vp) {
    double f = random01() * VAR(starblur_power) * 2;
    double angle = trunc(f);
    f = f - angle;
    double x = f * VAR(starblur_length);
    double z = sqrt(1 + sqr(x) - 2 * x * cos(VAR(starblur_alpha)));
    if (((int) angle) % 2)
        angle = M_2PI / VAR(starblur_power) * (((int) angle) / 2) + asin(sin(VAR(starblur_alpha)) * x / z);
    else
        angle = M_2PI / VAR(starblur_power) * (((int) angle) / 2) - asin(sin(VAR(starblur_alpha)) * x / z);
    z = z * sqrt(random01());

    double s, c;
    fsincos(angle - M_PI_2, &s, &c);

    FPx += VVAR * z * c;
    FPy += VVAR * z * s;
    return 1;
}

/* Random parameters: the values which make sense for this formula */
#ifdef APO_RANDOMIZE
APO_RANDOMIZE
{
    VAR(starblur_power) = RND_INT(3, 12); VAR(starblur_range) = RND(0.2, 0.9);
    return TRUE;
}
#endif
