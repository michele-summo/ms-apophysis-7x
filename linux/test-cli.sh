#!/usr/bin/env bash
# Prova la riga di comando. Uso: linux/test-cli.sh [comando...]   (default: linux/build/ApophysisMS)
# Gira senza schermo e con una home temporanea. Per Windows: linux/test-cli.sh wine linux/build/win64/ApophysisMS.exe
set -u
D=$(cd "$(dirname "$0")" && pwd); F=$D/tests/due.flame; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
bad=0; n=0
ok() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FALLITO $1"; sed 's/^/    /' "$T/out" | head -5; fi; }
run() { env -u WAYLAND_DISPLAY HOME="${KEEPHOME:-$T}" timeout 40 "${CMD[@]}" "$@" > "$T/out" 2> "$T/err"; rc=$?; tr -d '\r' < "$T/out" > "$T/o"; mv "$T/o" "$T/out"; cat "$T/err" >> "$T/all"; }
size() { magick identify -format '%wx%h' "$1" 2>/dev/null; }
lit() { [ "$(magick "$1" -alpha off -colorspace Gray -format '%[fx:mean>0.002?1:0]' info: 2>/dev/null)" = 1 ]; }
# grana: differenza media fra pixel vicini, per mille
grain() { magick "$1" -alpha off -colorspace Gray \( +clone -roll +1+0 \) -compose difference -composite -format '%[fx:int(mean*100000)]' info:; }
suite() {
  cp "$F" "$T/due.flame"; cd "$T"
  run --version;                                  ok versione     '[ $rc = 0 ] && grep -q "^Apophysis MS 1\.7" out'
  run --help;                                     ok aiuto        '[ $rc = 0 ] && grep -q -- --output out'
  run --info due.flame;                           ok info         '[ $rc = 0 ] && [ $(wc -l < out) = 2 ] && grep -q Beta out'
  run --plugins;                                  ok plugin       '[ $rc = 0 ] && [ $(wc -l < out) -ge 1 ]'
  run due.flame -o a.png -w 200 -q 5;             ok png          '[ $rc = 0 ] && [ "$(size a.png)" = 200x150 ] && lit a.png'
  run -n Beta due.flame --output=b.jpg --width=100 --height=100 -q 3 --quiet
                                                  ok jpg-nome     '[ $rc = 0 ] && [ "$(size b.jpg)" = 100x100 ] && lit b.jpg && [ ! -s out ]'
  run due.flame -i 2 -o c.bmp -H 60 -q 3 -s 2 -f 0.6 -j 1; ok bmp-indice '[ $rc = 0 ] && [ "$(size c.bmp)" = 80x60 ] && lit c.bmp'
  run due.flame -a -o t.png -w 80 -q 3 -t;        ok tutte-trasparenti '[ $rc = 0 ] && [ "$(magick t-001.png -format "%[fx:mean.a<1]" info:)" = 1 ] && [ -s t-002.png ]'
  run due.flame -o w.webp -w 200 -q 5;            ok webp         '[ $rc = 0 ] && [ "$(size w.webp)" = 200x150 ] && lit w.webp'
  run due.flame -o w9.webp -w 200 -q 5 --image-quality 5; ok webp-qualita '[ $rc = 0 ] && [ $(stat -c %s w9.webp) -lt $(stat -c %s w.webp) ]'
  run due.flame -o wl.webp -w 200 -q 5 --lossless -t; ok webp-senza-perdita '[ $rc = 0 ] && head -c 16 wl.webp | grep -q "VP8L" && [ "$(magick wl.webp -format "%[fx:mean.a<1]" info:)" = 1 ]'
  run due.flame -o x.png --lossless;              ok senza-perdita-altrui '[ $rc = 2 ]'
  run due.flame -o n0.png -w 160 -q 3;            ok senza-rumore '[ $rc = 0 ]'
  for m in "adaptive --noise-points 30 --noise-spread 6" "nlm --noise-strength 70 --noise-patch 2" "adaptive+nlm --noise-strength 40 --noise-space 3d --noise-tolerance 20" \
           "bilateral --noise-radius 6 --noise-falloff 80 --noise-strength 70" "median --noise-threshold 1 --noise-space 3d"; do
    run due.flame -o n.png -w 160 -q 3 --noise $m --speckles 40
                                                  ok "rumore-${m%% *}" '[ $rc = 0 ] && lit n.png && [ "$(grain n.png)" -lt "$(grain n0.png)" ]'
  done
  run due.flame -o x.png --noise boh;             ok rumore-ignoto '[ $rc = 2 ]'
  run due.flame -o x.png --noise-radius 5;        ok rumore-senza-metodo '[ $rc = 2 ]'
  run due.flame -o x.png -w 60 -q 2 --noise adaptive --noise-spread 40 --noise-points 900; ok rumore-oltre-cursore '[ $rc = 0 ] && [ -s x.png ]'; rm -f x.png
  run due.flame -o x.png --noise nlm --noise-strength 1001; ok rumore-limite '[ $rc = 2 ]'
  run due.flame -o x.png --noise adaptive --noise-strength 50; ok rumore-altrui '[ $rc = 2 ] && grep -q "not a parameter" err'
  run due.flame -o x.png --noise adaptive --noise-tolerance 5; ok rumore-tolleranza '[ $rc = 2 ]'
  run due.flame -o x.png -w 80 -q 2 --noise median --noise-balance -60 --spots 70 --spot-size 4; ok rumore-densita-colore '[ $rc = 0 ] && [ -s x.png ]'; rm -f x.png
  run due.flame -o x.png -w 80 -q 2 --spots 50; ok macchie-senza-metodo '[ $rc = 0 ] && [ -s x.png ]'; rm -f x.png
  run due.flame -o x.png --noise adaptive --noise-balance 1001; ok densita-limite '[ $rc = 2 ]'
  run due.flame -o x.png --spot-size 13;          ok macchie-limite '[ $rc = 2 ]'
  run due.flame -o x.png --noise adaptive --noise-space 4d; ok rumore-spazio '[ $rc = 2 ]'
  run due.flame --noise-points 40 --noise adaptive -o x.png -w 40 -q 2; ok rumore-ordine '[ $rc = 0 ] && [ -s x.png ]'; rm -f x.png
  cp "$D/tests/gruppi.flame" .
  hole() { magick "$1" -crop 20x20+150+150 +repage -colorspace Gray -format '%[fx:mean<0.02]' info:; }
  run gruppi.flame -i 1 -o g.png;                 ok reazioni-salvate '[ $rc = 0 ] && [ "$(hole g.png)" = 1 ]'
  run gruppi.flame -i 1 -o g.png --reactions none; ok reazioni-tolte '[ $rc = 0 ] && [ "$(hole g.png)" = 0 ]'
  run gruppi.flame -i 1 -o g.png --reactions A/B:gradient-color:color=FF0000:speed=2000; ok reazioni-scelte '[ $rc = 0 ] && [ "$(magick g.png -crop 20x20+150+150 +repage -format "%[fx:mean.r>0.5&&mean.b<0.1]" info:)" = 1 ]'
  run gruppi.flame -i 2 -o g.png;                 ok un-gruppo    '[ $rc = 0 ] && [ "$(hole g.png)" = 0 ]'
  run gruppi.flame -o x.png --reactions A/B:boh;  ok reazione-ignota '[ $rc = 2 ] && grep -q "invalid reactions" err'
  # piu' copie insieme non si disturbano (impostazioni ed elenco dei plugin sono in comune)
  p=(); for i in 1 2 3 4; do env -u WAYLAND_DISPLAY HOME="${KEEPHOME:-$T}" timeout 60 "${CMD[@]}" due.flame -o m$i.png -w 80 -q 2 --quiet >/dev/null 2>&1 & p+=($!); done
  rc=0; for i in "${p[@]}"; do wait $i || rc=1; done; ok insieme '[ $rc = 0 ] && [ -s m1.png ] && [ -s m2.png ] && [ -s m3.png ] && [ -s m4.png ]'
  run due.flame -w 80;                            ok senza-uscita '[ $rc = 2 ]'
  run due.flame -o x.gif;                         ok formato      '[ $rc = 2 ]'
  run --boh due.flame -o x.png;                   ok opzione      '[ $rc = 2 ] && [ ! -e x.png ]'
  run due.flame -w abc -o x.png;                  ok numero       '[ $rc = 2 ]'
  run due.flame -o;                               ok valore-mancante '[ $rc = 2 ]'
  run manca.flame -o x.png;                       ok file-assente '[ $rc = 1 ]'
  run due.flame -i 9 -o x.png;                    ok indice       '[ $rc = 1 ]'
  run due.flame -n Gamma -o x.png;                ok nome         '[ $rc = 1 ]'
  run due.flame -o manca/x.png;                   ok cartella     '[ $rc = 1 ]'
  cd - >/dev/null; rm -f "$T"/*.webp "$T"/*.png "$T"/*.jpg "$T"/*.bmp
}
if [ $# -gt 0 ]; then a=("$@"); l=$((${#a[@]}-1)); a[l]=$(realpath "${a[l]}"); CMD=("${a[@]}"); suite
else CMD=("$D/build/ApophysisMS"); suite; fi
echo "prove della riga di comando: $n, fallite: $bad"; [ $bad = 0 ]
