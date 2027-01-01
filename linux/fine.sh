#!/bin/sh
# Makes again the objects of apophysis7x/FineTextures/*.c, which are linked into the program.
# Needs gcc and, for Windows, x86_64-w64-mingw32-gcc (package gcc-mingw-w64-x86-64); set MINGW_CC to use another one.
set -e
cd "$(dirname "$0")/../apophysis7x/FineTextures"
W=${MINGW_CC:-x86_64-w64-mingw32-gcc}
command -v "$W" >/dev/null 2>&1 || W=$(ls "${XDG_CACHE_HOME:-$HOME/.cache}"/apophysis-build/tc/usr/bin/x86_64-w64-mingw32-gcc* | head -1)
O="-O3 -ffreestanding -fno-math-errno -fno-trapping-math -fno-stack-protector -fno-asynchronous-unwind-tables -fvisibility=hidden -Wall -Wno-unknown-pragmas"
mkdir -p linux win64
for t in linux win64; do
  # the stack of Windows is aligned for 16 bytes, not for 32
  if [ $t = linux ]; then c="${CC:-gcc} -fPIC -fcf-protection=none"; u=; else c=$W; u=-Wa,-muse-unaligned-vector-move; fi
  $c $O -c cpu.c -o $t/cpu.o
  $c $O -msse4.1 -DNAME=fine_sse4 -c fine.c -o $t/sse4.o
  $c $O -mavx2 -mfma $u -DNAME=fine_avx2 -c fine.c -o $t/avx2.o
done
ls -l linux win64
