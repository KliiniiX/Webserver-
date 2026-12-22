#!/bin/bash
# Legt Dienstbenutzer und Ordnerstruktur des Webshops an (mehrfach ausführbar)
set -euo pipefail
BASE=/srv/webshop
id webshop &>/dev/null || useradd --system --home-dir "$BASE" --shell /usr/sbin/nologin webshop
install -d -m 755 "$BASE" "$BASE/releases" "$BASE/shared" "$BASE/scripts"
install -d -m 750 -o webshop -g webshop "$BASE/logs"
install -d -m 700 "$BASE/backup"
