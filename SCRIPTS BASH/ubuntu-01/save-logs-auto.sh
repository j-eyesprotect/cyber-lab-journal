#!/bin/bash
echo "===== $(date '+%F %T') - Save Backups Logs ====="


DEST=/var/backups/logs-remote/$(date +%F_%H-%M-%S)
if  [ ! -f /var/backups/logs-remote/.last_backup ] || [ -n "$(find /var/log/remote -newer /var/backups/logs-remote/.last_backup)" ]; then
	echo "Changement détecté sur logs-remote, sauvegarde en cours"
	cp -r /var/log/remote/. $DEST
	chgrp adm $DEST
	chmod 2750 $DEST
	touch /var/backups/logs-remote/.last_backup
else
	echo "Aucun changement sur logs-remote, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/logs-remote | wc -l)
if [ "$COUNT" -gt 5 ]; then
		ls -1t /var/backups/logs-remote/ | tail -n +6 | while read -r ancien; do
			rm -rf /var/backups/logs-remote/$ancien
		done
fi
