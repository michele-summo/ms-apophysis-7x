#!/usr/bin/env python3
"""Compone lo splash (560x340) e lo inserisce in Forms/SplashForm.lfm; idem il logo di About.
Uso: genera.py fiocco.png      (fiocco.png = render di fiocco.flame con linux/build/aporender)
Servono ImageMagick, Inkscape e il font Noto Sans. Colori: palette di mikelab.it (tinta 215)."""
import base64, os, re, subprocess, sys, tempfile
D = os.path.dirname(os.path.abspath(__file__))
LFM = os.path.join(D, '..', '..', 'Forms', 'SplashForm.lfm')
tmp = tempfile.mkdtemp()
ft, svgf, png, bmp = (os.path.join(tmp, n) for n in ('f.png', 's.svg', 's.png', 's.bmp'))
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
def to_lfm(svg, w, h, lfm, copy=None):
    """disegna l'SVG e sostituisce la prima immagine della form (bitmap a 24 bit)"""
    subprocess.run(['inkscape', svg, '-o', png, '-w', str(w), '-h', str(h)], check=True, stderr=subprocess.DEVNULL)
    subprocess.run(['magick', png, '-alpha', 'off', '-type', 'TrueColor', 'BMP3:' + bmp], check=True)
    if copy: subprocess.run(['cp', png, copy], check=True)
    data = open(bmp, 'rb').read()
    hx = (b'\x07TBitmap' + len(data).to_bytes(4, 'little') + data).hex().upper()
    t = open(lfm, encoding='latin-1', newline='').read()
    nl = '\r\n' if '\r\n' in t else '\n'
    body = nl.join('      ' + hx[i:i + 64] for i in range(0, len(hx), 64))
    t, n = re.subn(r'Picture\.Data = \{.*?\}', lambda m: 'Picture.Data = {' + nl + body + '}', t, count=1, flags=re.S)
    assert n == 1
    open(lfm, 'w', encoding='latin-1', newline='').write(t)

to_lfm(svgf, 560, 340, LFM, sys.argv[2] if len(sys.argv) > 2 else None)
open(svgf, 'w').write(f'''<svg xmlns="http://www.w3.org/2000/svg" width="377" height="50" viewBox="0 0 377 50">
<rect width="377" height="50" fill="#0b1c38"/>
<svg x="12" y="8" width="38" height="34" viewBox="{vb}">{inner}</svg>
<text x="60" y="34" font-family="Noto Sans" font-weight="700" font-size="25" fill="#f8fafc">Apophysis <tspan fill="#9fc5f9">MS</tspan></text>
</svg>''')
to_lfm(svgf, 377, 50, os.path.join(D, '..', '..', 'Forms', 'About.lfm'), sys.argv[3] if len(sys.argv) > 3 else None)
