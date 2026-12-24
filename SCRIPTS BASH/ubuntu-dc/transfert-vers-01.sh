#!/bin/bash
echo "===== $(date '+%F %T') - Tranfert de sauvegarde automatisé par backupsync ====="

for DEPT in commerciaux administration direction informatique; do
    DERNIER=$(ls -1 /var/backups/entreprise/$DEPT | grep -E '^[0-9]{4}-' | tail -n 1)
    MARKER=/var/backups/entreprise/$DEPT/.last_sent
    SRC=/var/backups/entreprise/$DEPT/$DERNIER

    if [ ! -f "$MARKER" ] || [ "$SRC" -nt "$MARKER" ]; then
        echo "[$DEPT] Nouveau backup détecté : $DERNIER"
        if rsync -av -e "ssh -i /root/.ssh/backupsync_to_01" /var/backups/entreprise/$DEPT/ backupsync@ubuntu-01:$DEPT/; then
            touch "$MARKER"
            echo "[$DEPT] Transfert réussi"
        else
            echo "[$DEPT] Connexion à ubuntu-01 impossible, transfert ignoré"
        fi
    else
        echo "[$DEPT] Aucun nouveau backup à transférer"
    fi
done
