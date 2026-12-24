#!/bin/bash
echo "===== $(date '+%F %T') - nettoyage dossiers backup receive from 01 ====="


COUNT=$(ls -1t /var/backups/received-from-01/logs-remote/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
    ls -1t /var/backups/received-from-01/logs-remote/ | tail -n +6 | while read -r ancien; do
        rm -rf /var/backups/received-from-01/logs-remote/$ancien
        echo "=== dossier nettoyé : $ancien ==="
    done
else
    echo "=== rien à supprimer ==="
fi
