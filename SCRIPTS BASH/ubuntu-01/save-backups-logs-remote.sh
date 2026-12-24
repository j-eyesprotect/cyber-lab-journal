#!/bin/bash
echo "===== $(date '+%F %T') - Transfert de sauvegarde automatisé vers Ubuntu-DC ====="

DERNIER=$(ls -1 /var/backups/logs-remote | grep -E '^[0-9]{4}-' | tail -n 1)
MARKER=/var/backups/logs-remote/.last_sent
SRC=/var/backups/logs-remote/$DERNIER

if [ ! -f "$MARKER" ] || [ "$SRC" -nt "$MARKER" ]; then
    echo "Nouveau backup détecté : $DERNIER"
    if rsync -av -e "ssh -i /root/.ssh/backupsync_to_dc" /var/backups/logs-remote/ backupsync@ubuntu-dc:logs-remote/; then
        touch "$MARKER"
        echo "Transfert réussi"
    else
        echo "Connexion à ubuntu-dc impossible, transfert ignoré"
    fi
else
    echo "Aucun nouveau backup à transférer"
fi
