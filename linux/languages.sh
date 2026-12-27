#!/bin/sh
# Puts Languages/*.txt into Resources/languages.res, which the program is built with.
# Needs windres (package binutils-mingw-w64-x86-64); set WINDRES to use another one.
set -e
cd "$(dirname "$0")/../apophysis7x/Resources"
W=${WINDRES:-x86_64-w64-mingw32-windres}
command -v "$W" >/dev/null 2>&1 || W="${XDG_CACHE_HOME:-$HOME/.cache}/apophysis-build/tc/usr/bin/x86_64-w64-mingw32-windres"
"$W" -O res languages.rc -o languages.res
echo "languages.res: $(wc -c < languages.res) bytes"
