#!/bin/bash
# Schaltet auf die vorherige Version zurück
set -euo pipefail
BASE=/srv/webshop
CUR=$(readlink -f "$BASE/current")
PREV=$(ls -1d "$BASE"/releases/* | awk -v c="$CUR" '$0==c{print p; exit}{p=$0}')
[ -n "$PREV" ] || { echo "Keine ältere Version vorhanden" >&2; exit 1; }
ln -sfn "$PREV" "$BASE/current.tmp"; mv -T "$BASE/current.tmp" "$BASE/current"
systemctl restart webshop
echo "Aktiv: $PREV"
