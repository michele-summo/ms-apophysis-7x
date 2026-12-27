#!/usr/bin/env bash
# Builds windows/libwebp/libwebp.dll (64 bit) from the official source of libwebp, which the program loads to write
# WebP images. On Linux the library of the system is used (package libwebp7).
# Usage: linux/webp-win64.sh FOLDER_OF_THE_SOURCE   (libwebp-1.5.0.tar.gz unpacked, from
#   https://storage.googleapis.com/downloads.webmproject.org/releases/webp/)
# CC = the C compiler of mingw-w64
set -eu
R=$(cd "$(dirname "$0")/.." && pwd); S=$(cd "$1" && pwd); O=$R/windows/libwebp
E=$HOME/.cache/apophysis-build/tc/usr/bin
if [ -z "${CC:-}" ]; then
  CC=$(command -v x86_64-w64-mingw32-gcc || command -v x86_64-w64-mingw32-gcc-win32 || echo "$E/x86_64-w64-mingw32-gcc-win32")
fi
[ -d "$E" ] && export PATH=$E:$PATH
T=$(mktemp -d); trap 'rm -r "$T"' EXIT
cd "$T"
one() { local x=""; case $1 in *sse41*) x=-msse4.1;; *avx2*) x=-mavx2;; esac
  "$CC" -O2 -DNDEBUG -DWEBP_USE_THREAD -DWEBP_EXTERN='extern __declspec(dllexport)' $x -I"$S" -I"$S/src" -c "$S/$1" -o "$(echo "$1" | tr / _).o"; }
export -f one; export CC S
(cd "$S" && ls src/dec/*.c src/dsp/*.c src/enc/*.c src/utils/*.c sharpyuv/*.c) | grep -v "_\(neon\|msa\|mips32\|mips_dsp_r2\)\.c" | xargs -P 3 -I{} bash -c 'one {}'
mkdir -p "$O"
"$CC" -shared -static -static-libgcc -s -o "$O/libwebp.dll" ./*.o
cp "$S/COPYING" "$O/COPYING"
echo "$O/libwebp.dll: $(stat -c %s "$O/libwebp.dll") bytes"
