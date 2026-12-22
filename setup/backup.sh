#!/bin/bash
# Sichert Datenbank, Konfiguration und aktuelle Version (14 Tage Aufbewahrung)
set -euo pipefail
umask 077
DIR=/srv/webshop/backup
TS=$(date +%Y%m%d-%H%M%S)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mariadb-dump --single-transaction --databases webshop > "$TMP/webshop.sql"
REL=$(readlink -f /srv/webshop/current)
tar -czf "$DIR/webshop-$TS.tar.gz" -C "$TMP" webshop.sql -C / \
    etc/nginx etc/ssl/webshop etc/systemd/system/webshop.service \
    srv/webshop/shared srv/webshop/scripts "${REL#/}"
find "$DIR" -name 'webshop-*.tar.gz' -mtime +14 -delete
echo "$DIR/webshop-$TS.tar.gz"
