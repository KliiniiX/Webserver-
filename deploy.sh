#!/bin/bash
# Neue Shop-Version einspielen.  Aufruf: deploy.sh [GIT-URL [BRANCH/TAG]]
# Ohne URL wird die mitgelieferte Demo-App verwendet.
set -euo pipefail
umask 022
BASE=/srv/webshop
NEW="$BASE/releases/$(date +%Y%m%d-%H%M%S)"
OLD=$(readlink -f "$BASE/current" || true)
PY=$(cat "$BASE/shared/python-path")

install -d -o webshop -g webshop "$NEW"
trap 'rm -rf "$NEW"' ERR
cd "$NEW"
if [ -n "${1:-}" ]; then
    runuser -u webshop -- git clone --depth 1 ${2:+--branch "$2"} "$1" src
else
    cp -r "$BASE/shared/demo-app" src
    chown -R webshop:webshop src
fi
runuser -u webshop -- "$PY" -m venv venv
runuser -u webshop -- env HOME="$NEW" venv/bin/pip install --no-cache-dir wheel gunicorn -r src/requirements.txt
(cd src && runuser -u webshop -- ../venv/bin/python -B -c "from app import app")
chown -R root:root "$NEW"
trap - ERR

switch() { ln -sfn "$1" "$BASE/current.tmp"; mv -T "$BASE/current.tmp" "$BASE/current"; systemctl restart webshop; }
healthy() { for _ in $(seq 1 15); do curl -ksf https://localhost/health >/dev/null && return 0; sleep 1; done; return 1; }

switch "$NEW"
if healthy; then
    echo "Deployment erfolgreich: $NEW"
else
    echo "Health-Check fehlgeschlagen" >&2
    if [ -n "$OLD" ] && [ -d "$OLD" ]; then switch "$OLD"; echo "Zurückgerollt auf $OLD" >&2; fi
    exit 1
fi
# nur die letzten 5 Versionen behalten
ls -1d "$BASE"/releases/* | head -n -5 | xargs -r rm -rf
