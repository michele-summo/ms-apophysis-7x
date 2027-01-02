#!/usr/bin/env bash
# Prova la riga di comando. Uso: linux/test-cli.sh [comando...]   (default: linux/build/ApophysisMS)
# Gira senza schermo e con una home temporanea. Per Windows (Wine vuole uno schermo): xvfb-run -a linux/test-cli.sh wine linux/build/win64/ApophysisMS.exe
set -u
D=$(cd "$(dirname "$0")" && pwd); F=$D/tests/due.flame; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
bad=0; n=0
ok() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FALLITO $1"; { cat "$T/out"; tr '\r' '\n' < "$T/err" | grep -v '^ *[0-9]*%'; } | sed 's/^/    /' | head -8; fi; }
run() { env -u WAYLAND_DISPLAY HOME="${KEEPHOME:-$T}" timeout 240 "${CMD[@]}" "$@" > "$T/out" 2> "$T/err"; rc=$?; tr -d '\r' < "$T/out" > "$T/o"; mv "$T/o" "$T/out"; cat "$T/err" >> "$T/all"; }
size() { magick identify -format '%wx%h' "$1" 2>/dev/null; }
lit() { [ "$(magick "$1" -alpha off -colorspace Gray -format '%[fx:mean>0.002?1:0]' info: 2>/dev/null)" = 1 ]; }
# grana: differenza media fra pixel vicini, per mille
grain() { magick "$1" -alpha off -colorspace Gray \( +clone -roll +1+0 \) -compose difference -composite -format '%[fx:int(mean*100000)]' info:; }
# differenza fra due immagini, per mille
diff_of() { magick "$1" "$2" -alpha off -metric RMSE -compare -format '%[fx:int(1000*%[distortion])]' info: 2>/dev/null || echo 9999; }
suite() {
  cp "$F" "$T/due.flame"; cd "$T"
  run --version;                                  ok versione     '[ $rc = 0 ] && grep -q "^Apophysis MS 2\.10" out'
  # CPU: le quattro opzioni; quanto ne usa davvero lo dice il tempo di processore del programma (solo Linux)
  run due.flame -o cpu.png -w 160 -q 20 --cpu 50 --priority low --cores 0 ; ok 'CPU: opzioni insieme' '[ $rc = 0 ] && grep -q "1 threads, at most 50 % of the CPU, processors 0, low priority" out && lit cpu.png'
  run due.flame -o cpu.png -w 160 -q 20 --cores 0 --threads 3 ;     ok 'CPU: thread scelti'      '[ $rc = 0 ] && grep -q "3 threads, processors 0" out'
  # Trame fini: la stessa immagine, in meno tempo
  run due.flame -o ft0.png -w 320 -q 300 -j 1 --fine-textures off; r0=$rc; run due.flame -o ft1.png -w 320 -q 300 -j 1; r1=$rc; run due.flame -o ft2.png -w 320 -q 300 -j 1 --fine-textures on
  ok 'trame fini: la stessa immagine' '[ $r0$r1$rc = 000 ] && [ $(diff_of ft0.png ft1.png) -le 25 ] && [ $(diff_of ft0.png ft2.png) -le 25 ]'; rm -f ft?.png
  run due.flame -o ft0.png --fine-textures forse;  ok 'trame fini: valore sbagliato' '[ $rc = 2 ] && grep -q "fine-textures" err && [ ! -e ft0.png ]'
  run due.flame -o cpu.png -w 160 -q 20 ;                           ok 'CPU: senza opzioni'      '[ $rc = 0 ] && ! grep -q "of the CPU\|priority\|processors" out'
  for x in "--cpu 0" "--cpu 101" "--cpu x" "--cores 9999" "--cores 1-0" "--cores a" "--cores 700" "--priority high" "--threads 0"; do
    run due.flame -o no.png -w 60 -q 1 $x;                          ok "CPU: rifiuta $x"         '[ $rc = 2 ] && [ ! -e no.png ]'
  done
  if [ "${CMD[0]}" != wine ]; then
    N=$(nproc --all); share() { local a; a=$( { TIMEFORMAT='%R %U %S'; time run due.flame -o cpu.png -w 400 "$@"; } 2>&1 | tail -1 ); LC_ALL=C awk -v n="$N" '{ gsub(",", "."); printf "%d", 100 * ($2 + $3) / $1 / n }' <<< "$a"; }
    s=$(share -q 1500 --cpu 25);                                      ok "CPU: al 25 % ne usa $s"  '[ "$s" -le 31 ] && [ "$s" -ge 5 ]'
    s=$(share -q 500 --cpu 25 --threads 1 --noise nlm);              ok "CPU: un thread solo, $s"  '[ "$s" -le 31 ]'
    # la priorità è quella del programma mentre lavora; chi lo avvia già con una più bassa la tiene
    prio() { local q s="" k; "$1" -n "$2" env HOME="$T" "${CMD[@]}" due.flame -o lento.png -w 400 -q 100000 --cores 0 ${3:+--priority $3} >/dev/null 2>&1 & k=$!
      for _ in $(seq 60); do sleep 0.25; s=$(ps -o ni= -p $k | tr -d ' '); [ "$s" = "$4" ] && taskset -pc $k | grep -q ': 0$' && break; done; kill $k; wait $k 2>/dev/null; [ "$s" = "$4" ]; }
    N0=$(nice)
    ok 'CPU: priorità idle'   'prio nice 0 idle 19'
    ok 'CPU: priorità low'    'prio nice 0 low $((N0 > 10 ? N0 : 10))'
    ok 'CPU: priorità normale' 'prio nice 0 normal $N0'
    ok 'CPU: priorità già più bassa' 'prio nice 15 low $((N0 + 15 > 19 ? 19 : N0 + 15))'
  fi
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
  # una variazione o un parametro che qui non ci sono: si avverte e si va avanti
  sed '0,/<xform /s//<xform boh_forma="0.3" boh_grado="2" /' due.flame > boh.flame
  run boh.flame -i 1 -o x.png -w 60 -q 2;         ok variazione-ignota '[ $rc = 0 ] && [ -s x.png ] && grep -q "boh_forma, boh_grado" err'; rm -f x.png
  sed '0,/<xform /s//<finalxform color="0" linear="1" coefs="1 0 0 1 0 0" \/><xform /' due.flame > rotto.flame
  run rotto.flame -i 1 -o x.png -w 60 -q 2;       ok flame-non-valido '[ $rc = 1 ] && [ ! -e x.png ] && grep -q "not valid" err'
  sed 's/oversample="[^"]*"/oversample="3"/; s/ filter="[^"]*"/ filter="0.75"/; s/quality="[^"]*"/quality="7"/' due.flame > scritti.flame
  run scritti.flame -i 1 -o x.png -w 60 --raw x.aporender; ok valori-del-flame '[ $rc = 0 ] && grep -q "quality 7," out && grep -aq "oversample=\"3\" filter=\"0.75\" quality=\"7\"" x.aporender'; rm -f x.png x.aporender
  # punti che finiscono all'infinito: su Windows fermavano il rendering col RAW
  echo '<flame name="lontano" size="64 36" center="-0.08 0.19" scale="18" quality="1"><xform weight="1" color="1" expo="0.5" coefs="-0.545 0.171 -0.171 -0.545 0.97 0.248" expo_real="-1" expo_imaginary="1"/><xform weight="0.5" color="0" expo="0.5" coefs="0.437 -0.102 0.102 0.437 0.246 -0.23" expo_real="-1" expo_imaginary="1"/><xform weight="0.5" color="0" symmetry="1" julian="1" coefs="0.589 0 0 0.589 -0.155 0.541" julian_power="3" julian_dist="2" opacity="0"/></flame>' > lontano.flame
  run lontano.flame -o x.png -w 160 -q 20 --raw x.aporender; ok punti-all-infinito '[ $rc = 0 ] && [ -s x.png ] && [ -s x.aporender ]'; rm -f x.png x.aporender
  # pre_dc_image: un'immagine nel frattale, rossa a sinistra e trasparente a destra, in ogni formato; accanto al flame o dentro
  mkdir -p img; magick -size 40x20 xc:none -fill red -draw 'rectangle 0,0 19,19' PNG32:img/a.png; magick img/a.png -define webp:lossless=true img/a.webp; magick img/a.png img/a.tif; magick img/a.png img/a.gif
  magick img/a.png -background blue -flatten -quality 100 img/a.jpg; magick img/a.jpg BMP3:img/a.bmp; echo '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="20"><rect width="20" height="20" fill="#f00"/></svg>' > img/a.svg
  picture() { echo "<flame name=\"i\" size=\"80 40\" center=\"0 0\" scale=\"40\" quality=\"60\" background=\"0 0 0\" brightness=\"4\" gamma=\"4\"><xform weight=\"1\" color=\"0\" linear=\"1\" coefs=\"1 0 0 1 0 0\" pre_dc_image=\"1\" pre_dc_image_file=\"$1\" ${2-}/>${3-}</flame>" > i.flame; }
  # un punto a sinistra e uno a destra: cosa c'è
  here() { magick "$1" -alpha off -format '%[fx:p{20,20}.r>0.6&&p{20,20}.g<0.1&&p{20,20}.b<0.1?1:0] %[fx:p{60,20}.r+p{60,20}.g+p{60,20}.b<0.05?1:0] %[fx:p{60,20}.b>0.6&&p{60,20}.r<0.1?1:0]' info:; }
  for x in png webp tif gif svg jpg bmp; do picture "img/a.$x"; run i.flame -o i.png; w="1 1 0"; case $x in jpg|bmp) w="1 0 1";; esac; ok "immagine $x" '[ $rc = 0 ] && ! grep -q warning err && [ "$(here i.png)" = "$w" ]'; rm -f i.png; done
  picture img/a.png 'pre_dc_image_mode="1"' '<xform weight="1" color="1" opacity="0" blur="2" coefs="1 0 0 1 0 0"/>'; run i.flame -o i.png; ok 'immagine: dipinge' '[ $rc = 0 ] && [ "$(here i.png)" = "1 1 0" ]'
  picture '#46cb259cbc1686b3' '' "<image id=\"46cb259cbc1686b3\" name=\"a.svg\" data=\"$(printf '<svg xmlns="http://www.w3.org/2000/svg" width="2" height="1"><path fill="red" d="M0 0h1v1H0z"/></svg>' | base64 -w 0)\"/>"
  run i.flame -o i.png --raw i.aporender;         ok 'immagine: dentro il flame' '[ $rc = 0 ] && ! grep -q warning err && [ "$(here i.png)" = "1 1 0" ] && grep -aq "<image id=\"46cb259cbc1686b3\"" i.aporender'; rm -f i.png
  run --develop i.aporender -o i.png;             ok 'immagine: dal RAW' '[ $rc = 0 ] && [ "$(here i.png)" = "1 1 0" ]'; rm -f i.png i.aporender
  picture via/manca.png;  run i.flame -o i.png;   ok 'immagine: manca' '[ $rc = 0 ] && [ -s i.png ] && grep -q "manca.png" err'; rm -f i.png
  echo ciao > img/b.png; picture img/b.png; run i.flame -o i.png; ok 'immagine: non lo è' '[ $rc = 0 ] && [ -s i.png ] && grep -q "b.png" err'; rm -f i.png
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
  run due.flame -o x.png -w 80 -q 2 --noise statistical --noise-layer density=0-40/method=none --noise-layer shapes=60-100/method=adaptive/points=30 --raw x.aporender; ok strati '[ $rc = 0 ] && lit x.png'
  run --develop x.aporender -o y.png;             ok strati-nel-raw '[ $rc = 0 ] && [ $(diff_of x.png y.png) = 0 ]'
  run --develop x.aporender -o y.png --noise none --noise-layer method=statistical/strength=90; ok strati-da-soli '[ $rc = 0 ] && [ $(diff_of x.png y.png) -gt 10 ]'; rm -f x.png y.png x.aporender
  run due.flame -o x.png --noise-layer density=50-20; ok strato-sbagliato '[ $rc = 2 ] && grep -q "density=50-20" out err'
  run due.flame -o x.png --noise auto --noise-layer method=none; ok strati-e-auto '[ $rc = 2 ]'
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
  # lo sfondo del flame resta, tranne che con -t
  sed 's/background="[^"]*"/background="0.2 0.4 0.8"/' due.flame > sfondo.flame
  run sfondo.flame -o sf.png -w 80 -q 2;          ok sfondo       '[ "$(magick sf.png -format "%[pixel:p{0,0}]" info:)" = "srgb(51,102,204)" ]'
  # poca memoria: a fette, con lo stesso risultato
  run due.flame -o i0.png -w 300 -q 40;           ok intero       '[ $rc = 0 ] && ! grep -q parts out'
  run due.flame -o i1.png -w 300 -q 40 --memory 2; ok a-fette     '[ $rc = 0 ] && grep -q "calculated in [0-9]* parts" out && [ $(diff_of i0.png i1.png) -lt 40 ]'
  # il frattale e lo sfondo
  run sfondo.flame -o b0.png -w 200 -q 20;         ok sfondo-com-e '[ $rc = 0 ]'
  run sfondo.flame -o b1.png -w 200 -q 20 --backdrop light=100/light-size=50/blend=screen --raw b.aporender; ok sfondo-luce '[ $rc = 0 ] && [ $(magick b1.png -format "%[fx:int(10000*mean)]" info:) -gt $(magick b0.png -format "%[fx:int(10000*mean)]" info:) ]'
  run --develop b.aporender -o b2.png;             ok sfondo-nel-raw '[ $rc = 0 ] && [ $(diff_of b1.png b2.png) = 0 ]'
  run --develop b.aporender -o b3.png --backdrop none; ok sfondo-spento '[ $rc = 0 ] && [ $(diff_of b0.png b3.png) -lt 40 ]'
  run sfondo.flame -o b4.png -w 200 -q 20 --backdrop auto --memory 1; ok sfondo-auto '[ $rc = 0 ] && grep -q "Chosen: --backdrop " out'
  run --develop b.aporender -o b5.png -t --backdrop light=100; run --develop b.aporender -o b6.png -t --backdrop none; ok sfondo-trasparente-nulla '[ $rc = 0 ] && [ $(diff_of b5.png b6.png) = 0 ]'
  run sfondo.flame -o x.png --backdrop light=9000; ok sfondo-errato '[ $rc = 2 ] && [ ! -e x.png ]'
  run gruppi.flame -o g0.png -w 160 -q 15 --backdrop blend=hue:angle=90; ok sfondo-separatore-errato '[ $rc = 2 ] && [ ! -e g0.png ]'
  sed 's/background="[^"]*"/background="1 1 1"/' gruppi.flame > gs.flame
  run gs.flame -o g0.png -w 160 -q 15 --raw g.aporender --backdrop blend=contrast; ok sfondo-reazione '[ $rc = 0 ] && lit g0.png'
  run --develop g.aporender -o g1.png --backdrop none; ok sfondo-reazione-si-vede '[ $rc = 0 ] && [ $(diff_of g0.png g1.png) -gt 100 ]'
  run gs.flame -o g2.png -w 160 -q 15 --raw h.aporender --backdrop blend=contrast/speed=300/B:opacity=40:blend=hue:angle=90; ok sfondo-per-gruppo '[ $rc = 0 ] && [ $(diff_of g0.png g2.png) -gt 50 ]'
  run --develop h.aporender -o g3.png;             ok sfondo-per-gruppo-nel-raw '[ $rc = 0 ] && [ $(diff_of g2.png g3.png) = 0 ]'
  run gs.flame -o x.png --backdrop B:light-size=9; ok sfondo-gruppo-errato '[ $rc = 2 ] && [ ! -e x.png ]'
  run --backdrop shadow=40 sfondo.flame -o x.png -w 60 -q 2; ok sfondo-prima-del-file '[ $rc = 0 ] && lit x.png'; rm -f x.png
  # scelte automatiche: il rumore, i toni, dove
  run due.flame -o v0.png -w 200 -q 1;            ok senza-scelta '[ $rc = 0 ] && ! grep -q Chosen out'
  run due.flame -o v1.png -w 200 -q 1 --noise auto --raw v.aporender; ok rumore-auto '[ $rc = 0 ] && grep -q "Chosen: --noise " out && [ "$(grain v1.png)" -lt "$(grain v0.png)" ]'
  run --develop v.aporender -o v2.png;            ok rumore-auto-nel-raw '[ $rc = 0 ] && [ $(diff_of v1.png v2.png) = 0 ]'
  run --develop v.aporender -o v2.png --noise auto --noise-where 0,0,50,100; ok rumore-auto-zona '[ $rc = 0 ] && grep -q "Chosen: --noise" out'
  opt=$(sed -n 's/^Chosen: //p' out); run --develop v.aporender -o v3.png $opt; ok rumore-scelto-riscritto '[ $rc = 0 ] && [ $(diff_of v2.png v3.png) = 0 ]'
  run due.flame -o v4.png -w 200 -q 1 --tones auto --noise auto --noise-where sparse --memory 1; ok tutto-auto-a-fette '[ $rc = 0 ] && grep -q -e "--tones " out && grep -q -e "--noise " out && lit v4.png'
  run due.flame -o v5.png -w 100 -q 5 --tones 9,2,1,0.5; ok toni-dati '[ $rc = 0 ] && lit v5.png'
  run due.flame -o x.png --tones 1,2;             ok toni-errati '[ $rc = 2 ]'
  run due.flame -o x.png --noise auto --noise-points 5; ok auto-con-valori '[ $rc = 2 ]'
  run due.flame -o x.png --noise adaptive --noise-where sparse; ok dove-senza-auto '[ $rc = 2 ]'
  run due.flame -o x.png --noise adaptive --noise-where 60,0,40,9; ok zona-rovescia '[ $rc = 2 ]'
  run due.flame -o x.png -w 90 -q 3 --noise adaptive --noise-uniform 100 --noise-where 10,10,60,60; ok uniforme-in-una-zona '[ $rc = 0 ] && lit x.png'; rm -f x.png
  run due.flame -o v6.png -w 200 -q 500 --noise auto --tones auto --partial v.half --stop-after 0.005; run --resume v.half; ok auto-ripreso '[ $rc = 0 ] && grep -q -e "Chosen: --tones" out && grep -q -e "Chosen: --noise" out'
  # quanta riduzione: a mano, automatica, e quanta fuori dalla zona
  run --develop v.aporender -o a0.png --noise adaptive --noise-amount 0; run --develop v.aporender -o a1.png --noise adaptive --noise-amount 40; run --develop v.aporender -o a2.png --noise adaptive; run --develop v.aporender -o a3.png --noise none
  ok intensita '[ $rc = 0 ] && [ $(diff_of a0.png a3.png) = 0 ] && [ "$(grain a2.png)" -lt "$(grain a1.png)" ] && [ "$(grain a1.png)" -lt "$(grain a0.png)" ]'
  run --develop v.aporender -o a4.png --noise nlm --noise-strength 20 --noise-amount auto; ok intensita-auto '[ $rc = 0 ] && grep -q "Chosen: --noise nlm --noise-strength 20 " out'
  opt=$(sed -n 's/^Chosen: //p' out); run --develop v.aporender -o a5.png $opt; ok intensita-riscritta '[ $rc = 0 ] && [ $(diff_of a4.png a5.png) = 0 ]'
  run --develop v.aporender -o a6.png --noise auto --noise-amount 50; ok auto-a-meta '[ $rc = 0 ] && grep -q "Chosen: .*--noise-amount 50" out'
  run --develop v.aporender -o a7.png --noise adaptive --noise-where 0,0,50,100; run --develop v.aporender -o a8.png --noise adaptive --noise-where 0,0,50,100 --noise-rest 100
  ok fuori-dalla-zona '[ $rc = 0 ] && [ $(diff_of a8.png a2.png) = 0 ] && [ $(diff_of a7.png a2.png) != 0 ]'
  run --develop v.aporender -o a9.png --noise auto --noise-where 0,0,50,100 --noise-rest 0; ok fuori-niente '[ $rc = 0 ] && grep -q "Chosen: " out && ! grep -q -e "--noise-rest" out'
  run --develop v.aporender -o r1.png --noise auto --noise-remove 30; ok togline-un-terzo '[ $rc = 0 ] && grep -q -E "It removes (2[89]|3[012])%" out && ! grep -q -e "--noise-amount" out && [ "$(grain r1.png)" -lt "$(grain a0.png)" ]'
  # più di così si rovinerebbe: si ferma prima e lo dice
  run --develop v.aporender -o r5.png --noise auto --noise-remove 95; ok non-rovina '[ $rc = 0 ] && grep -q "95% cannot be reached here without spoiling the picture" out && [ "$(grain r5.png)" -lt "$(grain a0.png)" ]'
  run --develop v.aporender -o r2.png --noise median --noise-tune; ok solo-i-valori '[ $rc = 0 ] && grep -q "Chosen: --noise median --noise-radius" out && grep -q "It removes " out'
  run due.flame -o x.png --noise-tune;             ok valori-di-niente '[ $rc = 2 ]'
  run due.flame -o x.png --noise auto --noise-tune; ok auto-e-valori '[ $rc = 2 ]'
  run due.flame -o x.png --noise nlm --noise-remove 50; ok togliere-senza-scelta '[ $rc = 2 ]'
  run due.flame -o x.png --noise auto --noise-remove 100; ok togliere-tutto '[ $rc = 2 ]'
  run due.flame -o x.png --noise auto --noise-remove 50 --noise-amount 50; ok due-quantita '[ $rc = 2 ]'
  # su questo frattale il 12% è al limite: conta che ripreso cerchi ancora quello, con lo stesso algoritmo; un thread solo, o finirebbe prima di fermarsi
  run due.flame -o r3.png -w 600 -q 20 -j 1 --fine-textures off --noise nlm --noise-tune --noise-remove 12 --partial r.half --stop-after 0.005; run --resume r.half; ok valori-ripresi '[ $rc = 0 ] && grep -q "Chosen: --noise nlm" out && { grep -q -E "It removes 1[0-4]%" out || grep -q "12% cannot be reached" out; }'
  run due.flame -o r4.png -w 200 -q 500 --noise auto --noise-remove 40; ok gia-pulita '[ $rc = 0 ] && grep -q "40% cannot be reached here" out'
  run due.flame -o x.png --noise-amount 50;        ok intensita-di-niente '[ $rc = 2 ]'
  run due.flame -o x.png --noise median --noise-amount 501; ok intensita-limite '[ $rc = 2 ]'
  run due.flame -o x.png --noise median --noise-rest 20; ok fuori-senza-zona '[ $rc = 2 ]'
  run due.flame -o x.png --noise auto --noise-amount auto; ok due-scelte '[ $rc = 2 ]'
  run due.flame -o b1.png -w 200 -q 500 --noise nlm --noise-amount auto --partial b.half --stop-after 0.005; run --resume b.half; ok intensita-auto-ripresa '[ $rc = 0 ] && grep -q "Chosen: --noise nlm" out'
  # a metà e ripreso, anche più volte, con altri thread e meno memoria; densità alte, o finirebbe prima di fermarsi
  run due.flame -o h.png -w 300 -q 15000 --partial h.half --stop-after 0.01; ok a-meta '[ $rc = 3 ] && [ -s h.half ] && [ ! -e h.png ]'
  run --resume h.half -j 1 --stop-after 0.01;     ok di-nuovo     '[ $rc = 3 ] && [ -s h.half ] && grep -q "% done" out'
  run --resume h.half --memory 2 --partial h2.half; ok ripreso    '[ $rc = 0 ] && [ "$(size h.png)" = 300x225 ] && [ ! -e h.half ] && [ ! -e h2.half ] && [ $(diff_of i0.png h.png) -lt 40 ]'
  run due.flame -o j.webp -t -w 100 -q 20000 --lossless --partial j.half --stop-after 0.001; ok a-meta-trasparente '[ $rc = 3 ]'
  run --resume j.half -o k.jpg;                   ok serve-trasparenza '[ $rc = 1 ] && [ -s j.half ]'
  run --resume j.half --quiet;                    ok trasparente-ripreso '[ $rc = 0 ] && head -c 16 j.webp | grep -q VP8L && [ "$(magick j.webp -format "%[fx:mean.a<1]" info:)" = 1 ]'
  if [ ${#CMD[@]} = 1 ]; then      # Wine non passa i segnali
    for g in INT TERM; do
      env HOME="$T" timeout 40 "${CMD[@]}" due.flame -o s.png -w 300 -q 4000 --partial s.half > out 2> err & P=$!; sleep 2.5; pkill -$g -P $P; wait $P; rc=$?
      ok "segnale-$g" '[ $rc = 3 ] && [ -s s.half ] && [ ! -e s.png ]'
    done
    head -c $(($(stat -c %s s.half) / 2)) s.half > t.half; run --resume t.half; ok troncato '[ $rc = 1 ] && grep -q "t.half" err && [ -e t.half ]'
    rm -f s.half t.half
    run due.flame -o e.png -w 200 -q 900 --partial e.half --save-every 0.01; ok salva-ogni-tanto '[ $rc = 0 ] && [ -s e.png ] && [ ! -e e.half ]'
  fi
  # RAW: i contatori compressi, da cui l'immagine si rifa' senza ricalcolare
  run due.flame -o r1.png -w 300 -q 30 --raw r.aporender; ok raw   '[ $rc = 0 ] && [ -s r1.png ] && [ -s r.aporender ] && [ $(stat -c %s r.aporender) -lt 700000 ] && grep -q "r.aporender written" out'
  run --develop r.aporender -o r2.png;            ok sviluppato   '[ $rc = 0 ] && [ $(diff_of r1.png r2.png) = 0 ] && [ -s r.aporender ]'
  run --develop r.aporender -o r2.png -j 1 --memory 3; ok sviluppato-poca-memoria '[ $rc = 0 ] && [ $(diff_of r1.png r2.png) -le 1 ] && grep -q "in [0-9]* parts" out'
  run --develop r.aporender -o r3.png --noise adaptive+nlm --noise-space 3d --speckles 50; ok sviluppato-rumore '[ $rc = 0 ] && [ "$(grain r3.png)" -lt "$(grain r1.png)" ]'
  run --develop r.aporender -o r3.webp -t --lossless; ok sviluppato-trasparente '[ $rc = 0 ] && [ "$(magick r3.webp -format "%[fx:mean.a<1]" info:)" = 1 ]'
  rm -f r1.png; run --develop r.aporender --quiet; ok sviluppato-nome '[ $rc = 0 ] && [ -s r1.png ] && [ ! -s out ]'
  run --resume r.aporender -o r4.png;             ok raw-completo-ripreso '[ $rc = 0 ] && [ $(diff_of r2.png r4.png) -le 1 ] && [ -s r.aporender ]'
  run --develop r.aporender -q 5;                 ok sviluppo-altra-qualita '[ $rc = 2 ]'
  run --develop r.aporender --resume r.aporender; ok sviluppo-e-ripresa '[ $rc = 2 ]'
  run --develop r.aporender --noise-points 5;     ok sviluppo-senza-metodo '[ $rc = 2 ]'
  run --develop due.flame -o x.png;               ok sviluppo-altro-file '[ $rc = 1 ] && [ -s due.flame ]'
  run due.flame -o ra.png -w 300 -q 3000 --partial ra.half --stop-after 0.01; run --develop ra.half -o rb.png; ok parziale-cosi-com-e '[ $rc = 0 ] && lit rb.png && [ -s ra.half ]'
  run --resume ra.half -o rc.png --raw rc.aporender --stop-after 0.001; ok raw-in-sospeso '[ $rc = 3 ] && [ ! -e rc.aporender ] && [ -s ra.half ]'
  run due.flame -o rd.png -w 400 -q 400 --memory 3 --partial rd.half --stop-after 0.005; run --develop rd.half -o re.png; ok parziale-a-fette '[ $rc = 1 ] && grep -q "complete it" err && [ -s rd.half ]'
  run --resume rd.half --raw rd.half;             ok raw-sullo-stesso-file '[ $rc = 0 ] && [ -s rd.half ] && [ -s rd.png ]'
  run --develop rd.half -o re.png;                ok raw-dalle-fette '[ $rc = 0 ] && [ $(diff_of rd.png re.png) -le 1 ]'
  run due.flame -a -o rt.png -w 80 -q 3 --raw rt.aporender; ok raw-di-tutti '[ $rc = 0 ] && [ -s rt-001.aporender ] && [ -s rt-002.aporender ]'
  run due.flame -o x.png -w 60 -q 2 --raw non-esiste/x.aporender; ok raw-senza-cartella '[ $rc = 1 ] && [ -s x.png ]'; rm -f x.png
  run --resume due.flame;                         ok non-a-meta   '[ $rc = 1 ] && [ -s due.flame ]'
  run --resume h.half -w 80;                      ok ripreso-altra-misura '[ $rc = 2 ]'
  run due.flame -o x.png --stop-after 1;          ok ferma-senza-file '[ $rc = 2 ]'
  run due.flame -a -o x.png --partial x.half;     ok tutti-a-meta '[ $rc = 2 ]'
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
