#!/usr/bin/env bash
# Compila tutte le plugin. Uso: build.sh [linux|win64|win32]...   (default: tutti)
#   JOBS=n        processi paralleli (default 2)
#   MINGW_BIN=dir cartella con i compilatori mingw-w64, se non sono nel PATH
# I sorgenti non vengono modificati: si lavora su copie in work/.
set -u
B=$(cd "$(dirname "$0")" && pwd); R=$(dirname "$B")
MW=$R/ms-apophysis-plugins
T=$HOME/.cache/apophysis-build/tc/usr/bin   # mingw-w64 scaricato senza installarlo
[ -z "${MINGW_BIN:-}" ] && [ -d "$T" ] && MINGW_BIN=$T
[ -n "${MINGW_BIN:-}" ] && PATH=$PATH:$MINGW_BIN

pick() { for c in "$@"; do command -v "$c" >/dev/null && { echo "$c"; return; }; done; }

one() {   # target nome tipo sorgente
  local t=$1 n=$2 k=$3 src=$4 cc cxx out w=$B/work/$1/$2; local -a fl inc
  case $t in
    linux) cc=gcc cxx=g++ out=$n.x64.so; fl=(-fPIC -D_GNU_SOURCE -DX64 "-Wl,-Bsymbolic,-z,defs");;
    win64) cc=$(pick x86_64-w64-mingw32-gcc x86_64-w64-mingw32-gcc-win32) cxx=$(pick x86_64-w64-mingw32-g++ x86_64-w64-mingw32-g++-win32)
           out=$n.x64.dll; fl=(-DX64 -static -s);;
    win32) cc=$(pick i686-w64-mingw32-gcc i686-w64-mingw32-gcc-win32) cxx=$(pick i686-w64-mingw32-g++ i686-w64-mingw32-g++-win32)
           out=$n.x86.dll; fl=(-static -s -msse2 -mfpmath=sse -mstackrealign);;
  esac
  mkdir -p "$w" "$B/out/$t" "$B/log/$t"
  case $k in
    file) cp "$src" "$w/main.c"; inc=(-I"$B/include")
          case $n in truc_eralex*) fl+=("-DAM=(1./2147483647)");; checks) fl+=(-DAPO_OWN_LRINT);; esac;;
    dir)  cp "$src/$n.h" "$w/"; : > "$w/variable_info.h"; : > "$w/main.c"; inc=(-I"$B/include")
          [ -f "$src/variables.h" ] && { cp "$src/variables.h" "$w/"; echo '#include "variables.h"' > "$w/main.c"; }
          echo "#include \"$n.h\"" >> "$w/main.c"
          # queste dichiarano da se' la struttura vuota
          case $n in petal|post_spherical) fl+=(-DAPO_VIRTUALVAR);; esac;;
    mw)   cp "$src" "$w/main.cpp"; inc=(-I"$MW/_include")
          [ $t = linux ] && fl+=('-D__declspec(x)=__attribute__((visibility("default")))');;
  esac
  # -fno-math-errno: le radici diventano una sola istruzione. Non -ffast-math: i valori non validi contano
  if [ $k = mw ]; then
    set -- "$cxx" -std=gnu++17 -fpermissive -w -O2 -fno-math-errno -DNO_ASM -D_USE_MATH_DEFINES "${inc[@]}" -shared \
      -o "$B/out/$t/$out" "$w/main.cpp" "$MW/_include/c8lib.cpp" -x c++ "$MW/_include/pcg_basic.c" -x none "${fl[@]}" -lm
  else
    set -- "$cc" -std=gnu11 -fgnu89-inline -O2 -fno-math-errno "${inc[@]}" -shared -o "$B/out/$t/$out" "$w/main.c" "${fl[@]}" -lm
  fi
  rm -f "$B/out/$t/$out"
  if "$@" > "$B/log/$t/$n.log" 2>&1; then echo "OK   $t $n"; else echo "FAIL $t $n"; fi
}

list() {  # nome tipo sorgente
  local f d n
  for d in "$MW"/*/; do
    d=${d%/}; n=$(basename "$d")
    case $n in
      _include) ;;
      port_JWildfire) for f in "$d"/*.cpp; do echo "$(basename "$f" .cpp) mw $f"; done;;
      *) if [ -f "$d/variables.h" ]; then echo "$n dir $d"
         elif [ -f "$d/$n.h" ]; then echo "$n dir $d"
         elif [ -f "$d/$n.cpp" ]; then echo "$n mw $d/$n.cpp"
         elif [ -f "$d/$n.c" ]; then echo "$n file $d/$n.c"; fi;;
    esac
  done
}

if [ "${1:-}" = --one ]; then shift; one "$@"; exit; fi
[ -n "$(list)" ] || { echo "mancano i sorgenti: git clone https://github.com/michele-summo/ms-apophysis-plugins \"$MW\""; exit 2; }
[ $# -eq 0 ] && set -- linux win64 win32
for t in "$@"; do
  case $t in linux) c=$(pick gcc);; win64) c=$(pick x86_64-w64-mingw32-gcc{,-win32});; win32) c=$(pick i686-w64-mingw32-gcc{,-win32});; *) echo "obiettivo sconosciuto: $t"; exit 2;; esac
  [ -n "$c" ] || { echo "$t: compilatore non trovato (installa mingw-w64 o imposta MINGW_BIN)"; exit 2; }
  list | sed "s/^/$t /" | nice xargs -P "${JOBS:-2}" -L 1 "$B/build.sh" --one > "$B/result-$t.txt"
  echo "$t: $(grep -c ^OK "$B/result-$t.txt") ok, $(grep -c ^FAIL "$B/result-$t.txt") falliti"
  grep ^FAIL "$B/result-$t.txt"
done
true
