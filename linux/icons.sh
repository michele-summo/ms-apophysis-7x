#!/usr/bin/env bash
# Rebuilds apophysis7x/Resources/icons.res from the SVG drawings in Resources/icons.
# For each size there is one PNG with all the icons in a row, plus the list of their names.
# Needs Python 3, Inkscape, windres (as in languages.sh). Usage: linux/icons.sh [folder where the sheets are kept]
set -eu
R=$(cd "$(dirname "$0")/../apophysis7x/Resources" && pwd)
W=${WINDRES:-x86_64-w64-mingw32-windres}
command -v "$W" >/dev/null 2>&1 || W="${XDG_CACHE_HOME:-$HOME/.cache}/apophysis-build/tc/usr/bin/x86_64-w64-mingw32-windres"
T=${1:-}; if [ -z "$T" ]; then T=$(mktemp -d); trap 'rm -r "$T"' EXIT; fi
python3 - "$R/icons" "$T" <<'P'
import glob, os, re, sys
source, out = sys.argv[1:]
files = sorted(glob.glob(source + '/*.svg'))
body = []
for i, f in enumerate(files):
    s = open(f, encoding='utf-8').read()
    # the ids of the gradients must stay different in the common sheet
    s = re.sub(r'id="(\w+)"', rf'id="\g<1>{i}"', re.sub(r'url\(#(\w+)\)', rf'url(#\g<1>{i})', s))
    body.append(re.sub(r'<svg ', f'<svg x="{16 * i}" ', s, count=1))
with open(out + '/icons.svg', 'w', encoding='utf-8') as f:
    f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{16 * len(files)}" height="16">\n{"".join(body)}</svg>\n')
with open(out + '/icons.txt', 'w', encoding='utf-8') as f:
    f.write('\n'.join(os.path.basename(x)[:-4] for x in files))
P
{ for s in 16 20 24 28 32 40 48 64; do echo "export-filename:$T/icons$s.png; export-height:$s; export-do"; done; } > "$T/actions"
inkscape --actions="$(printf 'file-open:%s; ' "$T/icons.svg"; tr '\n' ';' < "$T/actions")" >/dev/null 2>&1
{ echo 'ICONS RCDATA "icons.txt"'; for s in 16 20 24 28 32 40 48 64; do echo "ICONS_$s RCDATA \"icons$s.png\""; done; } > "$T/icons.rc"
(cd "$T" && "$W" -O res icons.rc -o "$R/icons.res")
echo "icons.res: $(stat -c %s "$R/icons.res") bytes, $(($(wc -l < "$T/icons.txt") + 1)) icons"
