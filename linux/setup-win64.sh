#!/usr/bin/env bash
# Prepara, senza sudo, le librerie di Free Pascal e della LCL per Windows a 64 bit, usate da TARGET=win64.
# Servono: FPC e Lazarus per Linux (con i sorgenti della LCL), mingw-w64, i sorgenti di FPC
#   (pacchetto fpc-source-3.2.2, che viene solo scaricato ed estratto).
#   FPC, LAZ come in build.sh; MINGW_BIN = cartella di mingw-w64; WIN64_UNITS = destinazione
set -eu
C=${WIN64_CACHE:-$HOME/.cache/apophysis-build}; W=${WIN64_UNITS:-$C/win64}
E=$HOME/.cache/apophysis-build   # strumenti scaricati senza installarli, se il sistema non li ha
if [ -z "${FPC:-}" ] && ! command -v ppcx64 >/dev/null && [ -f "$E/env.sh" ]; then
  T=$C; . "$E/env.sh"; C=$T; PATH=$PATH:$E/laz/usr/bin
fi
[ -z "${MINGW_BIN:-}" ] && ! command -v x86_64-w64-mingw32-gcc >/dev/null && [ -d "$E/tc/usr/bin" ] && MINGW_BIN=$E/tc/usr/bin
LAZ=${LAZ:-$(ls -d /usr/lib/lazarus/* 2>/dev/null | sort -V | tail -1)}
FPC=${FPC:-$(command -v ppcx64)}; M=${MINGW_BIN:-/usr/bin}
MAKER=${FPCMAKE:-$(command -v fpcmake || command -v fpcmake-3.2.2 || true)}
F=${FPCSRC:-$C/fpcsrc/usr/share/fpcsrc/3.2.2}
if [ ! -d "$F/rtl" ]; then
  mkdir -p "$C/srcdeb" "$C/fpcsrc"; (cd "$C/srcdeb" && apt-get download fpc-source-3.2.2)
  dpkg-deb -x "$C"/srcdeb/fpc-source-3.2.2*.deb "$C/fpcsrc"
fi
mkdir -p "$W/rtl" "$W/units"
if [ ! -f "$W/rtl/system.ppu" ]; then
  # Debian toglie dai sorgenti i Makefile generati e questo elenco di file
  [ -f "$F/rtl/x86_64/makefile.cpu" ] || printf 'CPUNAMES=x86_64 math set\nCPUINCNAMES=$(addsuffix .inc,$(CPUNAMES))\n' > "$F/rtl/x86_64/makefile.cpu"
  ( cd "$F/rtl/win64" && FPCDIR=$F "$MAKER" -Tx86_64-win64 && PATH=$M:$PATH make OS_TARGET=win64 CPU_TARGET=x86_64 \
      OS_SOURCE=linux CPU_SOURCE=x86_64 FPC="$FPC" FPCDIR="$F" BINUTILSPREFIX=x86_64-w64-mingw32- OPT="-n -O2" )
  cp "$F"/rtl/units/x86_64-win64/* "$W/rtl/"
fi
{ echo "-Twin64"; echo "-XP$M/x86_64-w64-mingw32-"; echo "-FD$M"; echo "-Fu$W/rtl"; echo "-Fu$W/units"; echo "-Fl$W/units"; } > "$W/use.cfg"
{ cat "$W/use.cfg"; echo "-FU$W/units"; echo "-dLCL"; echo "-dLCLwin32"
  for p in rtl-objpas rtl-extra rtl-unicode rtl-console rtl-generics fcl-base fcl-image fcl-process fcl-xml fcl-json \
    fcl-registry fcl-res fcl-fpcunit fcl-net fcl-passrc winunits-base winunits-jedi paszlib pasjpeg hash regexpr chm; do
    for d in src src/inc src/win src/dummy; do [ ! -d "$F/packages/$p/$d" ] || printf -- '-Fu%s\n-Fi%s\n' "$F/packages/$p/$d" "$F/packages/$p/$d"; done
  done
  echo "-Fi$F/packages/rtl-objpas/src/common"
  for d in lcl lcl/interfaces/win32 lcl/interfaces lcl/widgetset lcl/forms lcl/include components/lazutils components/freetype packager/registration; do
    printf -- '-Fu%s\n-Fi%s\n' "$LAZ/$d" "$LAZ/$d"; done; } > "$W/lcl.cfg"
cat > "$W/tutte.lpr" <<'P'
program tutte; {$mode objfpc}{$H+}
uses Interfaces, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Dialogs, ExtDlgs, Buttons, Menus, Graphics, ClipBrd, Grids,
  Spin, ColorBox, ImgList, FileUtil, LazFileUtils, LazUTF8, Registry, Process, dynlibs, IniFiles, fpcunit, testregistry,
  testutils, testdecorator, fpImage, ShellApi, ShlObj, ActiveX, ComObj, FPReadPNG, FPWritePNG, FPReadJPEG, FPWriteJPEG,
  FPReadBMP, FPWriteBMP, IntfGraphics, LCLProc, ComboEx, ValEdit, CheckLst, FileCtrl, StrUtils, DateUtils, Contnrs, SyncObjs,
  Base64, zstream, Themes, LCLVersion, LResources, LazLogger, MaskEdit, EditBtn, ShellCtrls, ButtonPanel, regexpr,
  Generics.Collections, Generics.Defaults;
begin end.
P
"$FPC" -n "@$W/lcl.cfg" -MObjFPC -Sh -Scghi -O2 -l- -vew -FE"$W" "$W/tutte.lpr" | grep -E 'Error|Fatal|lines compiled' || true
[ -f "$W/tutte.exe" ] && echo "Pronto: TARGET=win64 linux/build.sh"
