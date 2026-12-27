#!/usr/bin/env bash
# Compila plugcheck a 64 e 32 bit. Uso: build.sh cartella_di_uscita   (MINGW_BIN = cartella di mingw-w64)
set -eu
D=$(cd "$(dirname "$0")" && pwd); B=${MINGW_BIN:+$MINGW_BIN/}; mkdir -p "$1"
cc() { for s in -gcc-win32 -gcc; do command -v "$B$1$s" >/dev/null && { echo "$B$1$s"; return; }; done; }
"$(cc x86_64-w64-mingw32)" -O2 -w -static -Wl,--image-base,0x400000,--disable-high-entropy-va,--disable-dynamicbase -o "$1/plugcheck64.exe" "$D/plugcheck.c"
"$(cc i686-w64-mingw32)" -O2 -w -static -o "$1/plugcheck32.exe" "$D/plugcheck.c"
# memoria sotto i 2 GB: toglie il bit LARGE_ADDRESS_AWARE (0x20) dall'intestazione PE
python3 -I - "$1/plugcheck64.exe" <<'P'
import struct, sys
b = bytearray(open(sys.argv[1], 'rb').read()); o = struct.unpack_from('<I', b, 60)[0] + 22
struct.pack_into('<H', b, o, struct.unpack_from('<H', b, o)[0] & ~0x20); open(sys.argv[1], 'wb').write(b)
P
