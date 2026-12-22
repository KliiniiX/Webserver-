#!/bin/bash
# Wiederherstellung.  Aufruf: restore.sh /srv/webshop/backup/webshop-....tar.gz
set -euo pipefail
FILE=${1:?Bitte Backup-Datei angeben}
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
tar -xzf "$FILE" -C "$TMP"
mariadb < "$TMP/webshop.sql"
cp -a "$TMP/etc/." /etc/
cp -a "$TMP/srv/webshop/." /srv/webshop/
REL=$(cd "$TMP" && ls -d srv/webshop/releases/*)
ln -sfn "/$REL" /srv/webshop/current.tmp; mv -T /srv/webshop/current.tmp /srv/webshop/current
systemctl daemon-reload
nginx -t
systemctl restart webshop nginx
curl -ksf --retry 10 --retry-all-errors --retry-delay 1 https://localhost/health && echo " - Wiederherstellung erfolgreich"
