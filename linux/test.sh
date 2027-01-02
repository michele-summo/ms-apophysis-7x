#!/usr/bin/env bash
# Compila ed esegue i test di unita'. Uso: linux/test.sh [gruppo...]   (Adattatori Motore Rumore Reazioni Memoria Raw Automatico Scelte Obiettivi TrameFini Sfondo Immagini Plugin Lingue Interfaccia Rendering RenderingAutomatico Finestre Editor Annulla AnnullaCaselle AnnullaTabelle AnnullaSposta AnnullaRuota AnnullaScala AnnullaRegolazioni AnnullaCursori AnnullaImmagine ComandiPrincipale ComandiEditor ComandiEditorAltri ComandiColori ComandiAltre ComandiNuovi Misure100 Misure125 Misure150 Misure175 Misure200)
# Usa una home temporanea, quindi non tocca la configurazione dell'utente. APO_SHOTS=dir salva le finestre, APO_LANG=it le prova in italiano.
set -u
D=$(cd "$(dirname "$0")" && pwd); O=$D/build
[ -n "${NOBUILD:-}" ] || "$D/build.sh" tests/apotests || exit 2
[ $# -gt 0 ] || set -- Adattatori Motore Rumore Reazioni Memoria Raw Automatico Scelte Obiettivi TrameFini Sfondo Immagini Plugin Lingue Interfaccia Rendering RenderingAutomatico Finestre Editor Annulla AnnullaCaselle AnnullaTabelle AnnullaSposta AnnullaRuota AnnullaScala AnnullaRegolazioni AnnullaCursori AnnullaImmagine ComandiPrincipale ComandiEditor ComandiEditorAltri ComandiColori ComandiAltre ComandiNuovi Misure100 Misure125 Misure150 Misure175 Misure200
T=$(mktemp -d); C=$(mktemp -d "$O/cache.XXXX"); rc=0; pids=()
# un solo schermo virtuale per tutti i gruppi
exec 3<>"$T/disp"; Xvfb -displayfd 3 -screen 0 1920x1080x24 -nolisten tcp >/dev/null 2>&1 & X=$!
trap 'kill $X 2>/dev/null; rm -rf "$T" "$C"' EXIT
for _ in $(seq 50); do [ -s "$T/disp" ] && break; sleep 0.1; done
export DISPLAY=:$(head -1 "$T/disp")
for g in "$@"; do
  mkdir -p "$T/$g/tmp"
  ( cd "$O" && HOME="$T/$g" TMPDIR="$T/$g/tmp" TEMP="$T/$g/tmp" XDG_CONFIG_HOME="$T/$g/.config" XDG_CACHE_HOME="$C" APO_FLAME="$D/tests/due.flame" \
      timeout "${LIMIT:-600}" ./apotests "$g" > "$T/$g.log" 2>&1 ) & pids+=($!)
  while [ $(($(jobs -rp | wc -l) - 1)) -ge "${JOBS:-2}" ]; do sleep 0.2; done
done
i=0; for g in "$@"; do wait "${pids[$i]}"; r=$?; i=$((i+1)); [ $r -eq 0 ] || rc=1; echo "== $g (codice $r)"; tail -n "${LINES_MAX:-40}" "$T/$g.log"; done
exit $rc
