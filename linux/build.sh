#!/usr/bin/env bash
# Compila Apophysis MS con Free Pascal + Lazarus LCL, per Linux o (da Linux) per Windows.
# Uso: [TARGET=linux|win64] linux/build.sh [programma]
#   programmi: ApophysisMS (predefinito), tests/apotests
#   FPC=ppcx64  LAZ=/usr/lib/lazarus/4.4  FPCCFG=file  WS=qt5|gtk2
#   Per win64 servono le librerie di FPC e della LCL per Windows: linux/setup-win64.sh le prepara.
# Per compilare direttamente su Windows vedi windows/build.cmd.
set -eu
D=$(cd "$(dirname "$0")" && pwd); S=$(dirname "$D"); B=$D/build
P=${1:-ApophysisMS}; TARGET=${TARGET:-linux}
# Senza Free Pascal nel sistema si usano gli strumenti scaricati nella cartella dell'utente
E=$HOME/.cache/apophysis-build/env.sh
if [ -z "${FPC:-}" ] && ! command -v ppcx64 fpc >/dev/null && [ -f "$E" ]; then . "$E"; fi
LAZ=${LAZ:-$(ls -d /usr/lib/lazarus/* 2>/dev/null | sort -V | tail -1)}
FPC=${FPC:-$(command -v ppcx64 || command -v fpc || true)}
[ -n "$FPC" ] && [ -n "$LAZ" ] || { echo "Servono Free Pascal e Lazarus (sudo apt install lcl-qt5 fpc), oppure le variabili FPC e LAZ" >&2; exit 2; }
case $TARGET in
  linux) O=$B; WS=${WS:-qt5};;
  win64) O=$B/win64; WS=win32; W=${WIN64_UNITS:-$HOME/.cache/apophysis-build/win64}
         [ -f "$W/use.cfg" ] || { echo "Manca $W/use.cfg: esegui prima linux/setup-win64.sh" >&2; exit 2; };;
  *) echo "TARGET sconosciuto: $TARGET" >&2; exit 2;;
esac
mkdir -p "$O/units"
# WebP: su Linux si usa la libreria del sistema
[ "$TARGET" = win64 ] && cp -u "$S/windows/libwebp/libwebp.dll" "$O/"
# Le immagini SVG di pre_dc_image: la libreria viene da linux/svg.sh
if [ "$TARGET" = win64 ]; then cp -u "$S/windows/svg/apophysis-svg.dll" "$O/"; else cp -u "$D/svg/libapophysis-svg.so" "$O/"; fi
# FPC non si accorge se e' cambiata solo la form, o il file delle lingue o delle icone: si toglie l'unita' gia' compilata
for f in "$S"/{Forms,System}/*.lfm "$S/Resources/languages.res" "$S/Resources/icons.res"; do
  u=${f##*/}; u=${u%.lfm}; [ "$u" = languages.res ] && u=Translation; [ "$u" = icons.res ] && u=Icons
  if [ -n "$(find "$O/units" -iname "$u.ppu" ! -newer "$f")" ]; then find "$O/units" -iname "$u.*" -delete; fi
done
opts=(-gl -Mdelphi -Sh -Sm -O2 -vew -l- -FU"$O/units" -FE"$O")
for d in ColorMap Compat Core FineTextures Flame Forms IO Rendering System Variations; do opts+=(-Fu"$S/$d" -Fi"$S/$d"); done
native=("${opts[@]}" "-dLCL${WS/win32/qt5}"
  -Fu"$LAZ/lcl/units/x86_64-linux" -Fu"$LAZ/lcl/units/x86_64-linux/${WS/win32/qt5}"
  -Fu"$LAZ/components/lazutils/lib/x86_64-linux" -Fu"$LAZ/packager/units/x86_64-linux")
# Le librerie Qt che il sistema non ha vanno accanto al programma, in lib/ (rpath, valido anche per le dipendenze)
native+=(-k--disable-new-dtags '-k-rpath=$ORIGIN/lib:$ORIGIN/../lib')
sys=$(/sbin/ldconfig -p)
for l in libQt5Pas.so.1 libQt5PrintSupport.so.5 libQt5X11Extras.so.5; do
  case $sys in *"$l "*) continue;; esac
  f=$(dirname "$(dirname "$(dirname "$LAZ")")")/lib/x86_64-linux-gnu/$l
  [ -f "$f" ] && { mkdir -p "$B/lib"; cp -Lu "$f" "$B/lib/$l"; }
done
[ -n "${FPCCFG:-}" ] && native=(-n "@$FPCCFG" "${native[@]}")
if [ "$TARGET" = win64 ]; then args=(-n "@$W/use.cfg" "${opts[@]}" -dLCLwin32); else args=("${native[@]}"); fi
case $P in tests/*) P=$D/$P;; *) P=$S/$P;; esac
exec "$FPC" "${args[@]}" "$P.lpr"
