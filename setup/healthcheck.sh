#!/bin/bash
# Einfache Überwachung: startet Dienste neu, wenn der Shop nicht antwortet
curl -ksf --max-time 5 https://localhost/health >/dev/null && exit 0
logger -t webshop-health "Health-Check fehlgeschlagen - Neustart"
systemctl restart mariadb webshop nginx
