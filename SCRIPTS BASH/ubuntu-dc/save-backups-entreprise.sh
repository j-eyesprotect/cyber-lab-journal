#!/bin/bash
echo "===== $(date '+%F %T') - Sauvegarde régulière dossiers entreprise ====="



DEST1=/var/backups/entreprise/direction/$(date +%F_%H-%M-%S)
if [ ! -f /var/backups/entreprise/direction/.last_backup ] || [ -n "$(find /srv/entreprise/direction -newer /var/backups/entreprise/direction/.last_backup)" ]; then
    echo "Changement détecté sur direction, sauvegarde en cours"
    cp -r /srv/entreprise/direction/. $DEST1 
    chgrp 2001115 $DEST1
    chmod 2750 $DEST1
    touch /var/backups/entreprise/direction/.last_backup
else
    echo "Aucun changement sur direction, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/entreprise/direction/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
	ls -1t /var/backups/entreprise/direction/ | tail -n +6 | while read -r ancien; do
		rm -rf /var/backups/entreprise/direction/$ancien
	done
fi



DEST2=/var/backups/entreprise/administration/$(date +%F_%H-%M-%S)
if [ ! -f /var/backups/entreprise/administration/.last_backup ] || [ -n "$(find /srv/entreprise/administration -newer /var/backups/entreprise/administration/.last_backup)" ]; then
    echo "Changement détecté sur administration, sauvegarde en cours"
    cp -r /srv/entreprise/administration/. $DEST2
    chgrp 2001113 $DEST2
    chmod 2750 $DEST2
    touch /var/backups/entreprise/administration/.last_backup
else
    echo "Aucun changement sur administration, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/entreprise/administration/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
        ls -1t /var/backups/entreprise/administration/ | tail -n +6 | while read -r ancien; do
                rm -rf /var/backups/entreprise/administration/$ancien
        done
fi



DEST3=/var/backups/entreprise/commerciaux/$(date +%F_%H-%M-%S)
if [ ! -f /var/backups/entreprise/commerciaux/.last_backup ] || [ -n "$(find /srv/entreprise/commerciaux -newer /var/backups/entreprise/commerciaux/.last_backup)" ]; then
    echo "Changement détecté sur commerciaux, sauvegarde en cours"
    cp -r /srv/entreprise/commerciaux/. $DEST3
    chgrp 2001114 $DEST3
    chmod 2750 $DEST3
    touch /var/backups/entreprise/commerciaux/.last_backup
else
    echo "Aucun changement sur commerciaux, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/entreprise/commerciaux/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
        ls -1t /var/backups/entreprise/commerciaux/ | tail -n +6 | while read -r ancien; do
                rm -rf /var/backups/entreprise/commerciaux/$ancien
        done
fi



DEST4=/var/backups/entreprise/informatique/$(date +%F_%H-%M-%S)
if [ ! -f /var/backups/entreprise/informatique/.last_backup ] || [ -n "$(find /srv/entreprise/informatique -newer /var/backups/entreprise/informatique/.last_backup)" ]; then
    echo "Changement détecté sur informatique, sauvegarde en cours"
    cp -r /srv/entreprise/informatique/. $DEST4
    chgrp 2001116 $DEST4
    chmod 2750 $DEST4
    touch /var/backups/entreprise/informatique/.last_backup
else
    echo "Aucun changement sur informatique, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/entreprise/informatique/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
        ls -1t /var/backups/entreprise/informatique/ | tail -n +6 | while read -r ancien; do
                rm -rf /var/backups/entreprise/informatique/$ancien
        done
fi

