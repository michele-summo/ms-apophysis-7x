#!/usr/bin/env python3
"""Disegna lo splash (560x340) e il logo di About (377x50) a ogni scala dello schermo e li mette in Resources/splash.res:
il programma sceglie quello della sua misura (Core/Pictures.pas), senza ingrandire niente.
Uso: genera.py fiocco.png      (render di fiocco.flame: ApophysisMS fiocco.flame -o fiocco.png -w 1520)
Servono ImageMagick, Inkscape, windres e il font Noto Sans. Colori: palette di mikelab.it (tinta 215)."""
import base64, os, re, shutil, subprocess, sys, tempfile
D = os.path.dirname(os.path.abspath(__file__))
SCALES = (100, 125, 150, 175, 200, 250, 300)    # le stesse di Core/Pictures.pas
tmp = tempfile.mkdtemp()
ft, svgf = (os.path.join(tmp, n) for n in ('f.png', 's.svg'))
rc = []
# luminosita' -> trasparenza, cosi' il fondo resta quello del sito
subprocess.run(['magick', sys.argv[1], '-alpha', 'off', '(', '+clone', '-colorspace', 'gray', '-auto-level', '-gamma', '1.6', ')',
                '-compose', 'CopyOpacity', '-composite', ft], check=True)
logo = open(os.path.join(D, 'simbolo.svg')).read()
vb = re.search(r'viewBox="([^"]+)"', logo)[1]
inner = logo[logo.index('>') + 1:logo.rindex('</svg>')]
img = base64.b64encode(open(ft, 'rb').read()).decode()
open(svgf, 'w').write(f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="560" height="340" viewBox="0 0 560 340">
<defs><linearGradient id="bg" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#0b1c38"/><stop offset="1" stop-color="#152b47"/></linearGradient>
<linearGradient id="fa" x1="0" y1="0" x2="1" y2="0"><stop offset="0.1" stop-color="#fff" stop-opacity="0"/><stop offset="0.55" stop-color="#fff"/></linearGradient>
<mask id="m"><rect x="200" y="-70" width="440" height="440" fill="url(#fa)"/></mask><clipPath id="c"><rect width="560" height="305"/></clipPath></defs>
<rect width="560" height="340" fill="url(#bg)"/>
<g clip-path="url(#c)"><g mask="url(#m)"><image x="200" y="-68" width="440" height="440" xlink:href="data:image/png;base64,{img}"/></g></g>
<svg x="36" y="40" width="66" height="58" viewBox="{vb}">{inner}</svg>
<text x="34" y="176" font-family="Noto Sans" font-weight="700" font-size="46" fill="#f8fafc">Apophysis <tspan fill="#9fc5f9">MS</tspan></text>
<text x="37" y="206" font-family="Noto Sans" font-size="15" fill="#c3d3ea">Fractal flame editor</text>
<rect y="306" width="560" height="34" fill="#0a1a33"/><rect y="305" width="560" height="1" fill="#9fc5f9" opacity="0.35"/>
<text x="544" y="328" text-anchor="end" font-family="Noto Sans" font-weight="600" font-size="12" fill="#9fc5f9">mikelab.it</text>
</svg>''')
def draw(name, w, h):
    for k in SCALES:
        f = f'{name}_{k}'
        subprocess.run(['inkscape', svgf, '-o', os.path.join(tmp, f + '.png'), '-w', str(round(w * k / 100)), '-h', str(round(h * k / 100))],
                       check=True, stderr=subprocess.DEVNULL)
        subprocess.run(['magick', os.path.join(tmp, f + '.png'), '-alpha', 'off', '-sampling-factor', '4:4:4', '-quality', '94', os.path.join(tmp, f + '.jpg')], check=True)
        rc.append(f'{f} RCDATA "{f}.jpg"')

draw('SPLASH', 560, 340)
open(svgf, 'w').write(f'''<svg xmlns="http://www.w3.org/2000/svg" width="377" height="50" viewBox="0 0 377 50">
<rect width="377" height="50" fill="#0b1c38"/>
<svg x="12" y="8" width="38" height="34" viewBox="{vb}">{inner}</svg>
<text x="60" y="34" font-family="Noto Sans" font-weight="700" font-size="25" fill="#f8fafc">Apophysis <tspan fill="#9fc5f9">MS</tspan></text>
</svg>''')
draw('LOGO', 377, 50)
open(os.path.join(tmp, 'splash.rc'), 'w').write('\n'.join(rc) + '\n')
windres = os.environ.get('WINDRES') or shutil.which('x86_64-w64-mingw32-windres') or os.path.join(
    os.environ.get('XDG_CACHE_HOME', os.path.expanduser('~/.cache')), 'apophysis-build/tc/usr/bin/x86_64-w64-mingw32-windres')
out = os.path.abspath(os.path.join(D, '..', 'splash.res'))
subprocess.run([windres, '-O', 'res', 'splash.rc', '-o', out], cwd=tmp, check=True)
if len(sys.argv) > 2: subprocess.run(['cp', '-r', tmp, sys.argv[2]], check=True)
shutil.rmtree(tmp)
print('splash.res:', os.path.getsize(out), 'bytes')
