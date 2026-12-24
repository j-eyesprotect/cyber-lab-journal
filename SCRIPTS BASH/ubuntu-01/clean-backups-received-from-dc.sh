#!/bin/bash
echo "===== $(date '+%F %T') - nettoyage dossiers backup receive from DC ====="

for DEPT in commerciaux administration direction informatique; do

    COUNT=$(ls -1t /var/backups/received-from-dc/$DEPT/ | wc -l)
    if [ "$COUNT" -gt 5 ]; then
        ls -1t /var/backups/received-from-dc/$DEPT/ | tail -n +6 | while read -r ancien; do
            rm -rf /var/backups/received-from-dc/$DEPT/$ancien
            echo "[$DEPT]=== dossier nettoyé ==="
        done
    else
        echo "[$DEPT]=== rien à supprimer ==="
    fi
done
