#!/bin/bash
# Komplette Einrichtung des Shop-Webservers (Ubuntu Server 26.04). Aufruf: sudo bash setup.sh
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Bitte mit sudo ausführen" >&2; exit 1; }
SRC=$(dirname "$(readlink -f "$0")")
. "$SRC/accounts.env"
export DEBIAN_FRONTEND=noninteractive

echo "== 1/8 Pakete =="
apt-get update
apt-get -y upgrade
apt-get -y install nginx mariadb-server ufw git curl openssl snapd unattended-upgrades

echo "== 2/8 Python 3.15 =="
snap list astral-uv &>/dev/null || snap install astral-uv --classic
export UV_PYTHON_INSTALL_DIR=/opt/python
/snap/bin/uv python install 3.15
PYBIN=$(/snap/bin/uv python find --managed-python 3.15)
chmod -R a+rX /opt/python

echo "== 3/8 Ordnerstruktur =="
bash "$SRC/ordnerstruktur.sh"
BASE=/srv/webshop
echo "$PYBIN" > $BASE/shared/python-path
chmod 644 $BASE/shared/python-path
for s in ordnerstruktur deploy rollback backup restore healthcheck; do
    install -m 750 "$SRC/$s.sh" "$BASE/scripts/$s.sh"
done
rm -rf $BASE/shared/demo-app
cp -r "$SRC/app" $BASE/shared/demo-app
chmod -R u=rwX,go=rX $BASE/shared/demo-app

echo "== 4/8 Datenbank =="
systemctl enable --now mariadb
mariadb <<SQL
CREATE DATABASE IF NOT EXISTS webshop CHARACTER SET utf8mb4;
CREATE USER IF NOT EXISTS 'webshop'@'localhost' IDENTIFIED BY '$DB_PW';
ALTER USER 'webshop'@'localhost' IDENTIFIED BY '$DB_PW';
GRANT SELECT, INSERT, UPDATE, DELETE ON webshop.* TO 'webshop'@'localhost';
CREATE TABLE IF NOT EXISTS webshop.produkte (id INT AUTO_INCREMENT PRIMARY KEY, name VARCHAR(80) UNIQUE, preis DECIMAL(8,2));
INSERT IGNORE INTO webshop.produkte (name, preis) VALUES ('Netzwerkkabel Cat6', 4.90), ('Switch 8-Port', 29.90), ('USV 900VA', 119.00);
SQL
(umask 027; printf 'DB_PASSWORD=%s\n' "$DB_PW" > $BASE/shared/webshop.env)
chown root:webshop $BASE/shared/webshop.env

echo "== 5/8 Gunicorn-Dienst =="
cat > /etc/systemd/system/webshop.service <<'UNIT'
[Unit]
Description=Gunicorn Webshop
After=network.target mariadb.service
StartLimitIntervalSec=0

[Service]
User=webshop
Group=www-data
RuntimeDirectory=webshop
RuntimeDirectoryMode=0750
Environment=HOME=/run/webshop PYTHONDONTWRITEBYTECODE=1
EnvironmentFile=/srv/webshop/shared/webshop.env
WorkingDirectory=/srv/webshop/current/src
ExecStart=/srv/webshop/current/venv/bin/gunicorn --workers 9 --umask 007 --bind unix:/run/webshop/webshop.sock app:app
Restart=always
RestartSec=2
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable webshop

echo "== 6/8 NGINX + HTTPS =="
install -d -m 700 /etc/ssl/webshop
[ -f /etc/ssl/webshop/shop.crt ] || openssl req -x509 -newkey rsa:4096 -sha256 -days 365 -nodes \
    -keyout /etc/ssl/webshop/shop.key -out /etc/ssl/webshop/shop.crt \
    -subj "/C=DE/O=E3FS1/CN=shop-webserver" \
    -addext "subjectAltName=DNS:shop-webserver,DNS:localhost,IP:127.0.0.1"
cat > /etc/nginx/sites-available/webshop <<'NGINX'
upstream webshop_app {
    server unix:/run/webshop/webshop.sock;   # weitere Backends hier ergänzen
}
limit_req_zone $binary_remote_addr zone=shop:10m rate=20r/s;

server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;
    http2 on;
    server_name _;
    server_tokens off;

    ssl_certificate     /etc/ssl/webshop/shop.crt;
    ssl_certificate_key /etc/ssl/webshop/shop.key;
    ssl_protocols TLSv1.2 TLSv1.3;

    add_header Strict-Transport-Security "max-age=31536000" always;
    add_header X-Content-Type-Options nosniff always;
    add_header X-Frame-Options DENY always;

    location / {
        limit_req zone=shop burst=40 nodelay;
        proxy_pass http://webshop_app;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
NGINX
ln -sfn /etc/nginx/sites-available/webshop /etc/nginx/sites-enabled/webshop
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl enable nginx
systemctl restart nginx

echo "== 7/8 Firewall =="
ufw default deny incoming
ufw default allow outgoing
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

echo "== 8/8 Deployment, Backup, Überwachung =="
bash $BASE/scripts/deploy.sh
timer() {  # Name, Skript, Zeitplan
    printf '[Unit]\nDescription=%s\n[Service]\nType=oneshot\nExecStart=/srv/webshop/scripts/%s\n' "$1" "$2" > /etc/systemd/system/$1.service
    printf '[Unit]\nDescription=Timer %s\n[Timer]\n%s\nPersistent=true\n[Install]\nWantedBy=timers.target\n' "$1" "$3" > /etc/systemd/system/$1.timer
    systemctl daemon-reload
    systemctl enable --now $1.timer
}
timer webshop-backup backup.sh "OnCalendar=*-*-* 02:00"
timer webshop-health healthcheck.sh "OnCalendar=minutely"
bash $BASE/scripts/backup.sh

# Administrator-Passwort erst am Ende auf das neue, starke Passwort setzen
echo "administrator:$ADMIN_PW" | chpasswd
echo
echo "FERTIG. Test: https://localhost  -  neues Administrator-Passwort steht in der Dokumentation."
