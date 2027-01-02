#!/usr/bin/env bash
# Builds the library which draws the SVG images of pre_dc_image: windows/svg/apophysis-svg.dll (64 bit) and
# linux/svg/libapophysis-svg.so. They contain lunasvg and plutovg (MIT licence) and need nothing else.
# Usage: linux/svg.sh FOLDER_OF_THE_SOURCE [linux|win64]   (lunasvg-3.5.0 unpacked, from https://github.com/sammycage/lunasvg)
set -eu
TARGETS=${2:-both}          # linux, win64 or both
R=$(cd "$(dirname "$0")/.." && pwd); S=$(cd "$1" && pwd); E=$HOME/.cache/apophysis-build/tc/usr/bin
[ -d "$E" ] && export PATH=$PATH:$E
M=$(command -v x86_64-w64-mingw32-g++ || command -v x86_64-w64-mingw32-g++-win32)
T=$(mktemp -d); trap 'rm -r "$T"' EXIT
cp -r "$S" "$T/s"
# no files named by an image: only what is inside it
F=$T/s/source/svgelement.cpp
[ "$(grep -c 'return plutovg_surface_load_from_image_file(href.data());' "$F")" = 1 ] || { echo "svg.sh: lunasvg has changed, look at loadImageResource" >&2; exit 1; }
sed -i 's/return plutovg_surface_load_from_image_file(href.data());/return Bitmap();/' "$F"
# on Linux: the oldest version of these functions, otherwise only a system as new as this one could load the library
for f in atan2f fmodf sqrtf hypotf hypot acosf; do echo "__asm__(\".symver $f, $f@GLIBC_2.2.5\");"; done > "$T/old.h"
# make TARGET CXX CC LINK_OPTIONS...
make_() { local o=$T/$1 cxx=$2 cc=$3 out=$4; shift 4; mkdir -p "$o"
  local d="-O2 -DNDEBUG -DLUNASVG_BUILD_STATIC -DPLUTOVG_BUILD_STATIC -ffunction-sections -fdata-sections -fvisibility=hidden -I$T/s/include -I$T/s/source -I$T/s/plutovg/include"
  for f in "$T"/s/plutovg/source/*.c; do echo "$cc -std=gnu11 $d -c $f -o $o/$(basename "$f").o"; done > "$o/list"
  for f in "$T"/s/source/*.cpp "$R/linux/svg/apophysis-svg.cpp"; do echo "$cxx -std=c++17 -fvisibility-inlines-hidden $d -c $f -o $o/$(basename "$f").o"; done >> "$o/list"
  nice xargs -P 3 -I{} sh -c '{}' < "$o/list"
  $cxx -shared -s -Wl,--gc-sections -o "$out" "$o"/*.o "$@"; echo "$out: $(stat -c %s "$out") bytes"; }
mkdir -p "$R/windows/svg" "$R/linux/svg"
[ "$TARGETS" = win64 ] || make_ linux "g++ -fPIC -include $T/old.h" "gcc -fPIC -include $T/old.h" "$R/linux/svg/libapophysis-svg.so" -shared-libgcc -static-libstdc++ -Wl,--exclude-libs,ALL -lm -lpthread
[ "$TARGETS" = linux ] || make_ win64 "$M" "${M/g++/gcc}" "$R/windows/svg/apophysis-svg.dll" -static
for d in windows linux; do { echo "lunasvg"; echo; cat "$S/LICENSE"; echo; echo "plutovg"; echo; cat "$S/plutovg/LICENSE"; echo; echo "Part of plutovg comes from FreeType:"; echo; cat "$S/plutovg/source/FTL.TXT"; } > "$R/$d/svg/COPYING"; done
