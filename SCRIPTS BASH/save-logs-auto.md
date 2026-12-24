---
tags: [TSSR, script, bash, cron, logs, sauvegarde]
---

# save-logs-auto.sh : sauvegarder les logs reçus

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

Copie le dossier des logs centralisés `/var/log/remote` dans un dossier daté de `/var/backups/logs-remote/`, seulement si quelque chose a changé. Il garde les 5 sauvegardes les plus récentes.

- Machine : `Ubuntu-01`
- Emplacement : `/usr/local/bin/save-logs-auto.sh`

## La chaîne des logs

| Ordre | Script | Machine | Quand | Rôle |
|---|---|---|---|---|
| 1 | [[save-logs-auto]] | `Ubuntu-01` | chaque heure à :00 | sauvegarde les logs s'ils ont changé, en garde 5 |
| 2 | [[save-backups-logs-remote]] | `Ubuntu-01` | chaque heure à :05 | envoie ces sauvegardes à `Ubuntu-DC` |
| 3 | [[clean-backups-received-from-01]] | `Ubuntu-DC` | chaque heure à :10 | nettoie ce qui est reçu |

## Lancer à la main

```bash
sudo /usr/local/bin/save-logs-auto.sh
```

Au-delà de 5 sauvegardes, il supprime les plus anciennes.

## Automatisation (crontab de root)

```text
0 * * * * /usr/local/bin/save-logs-auto.sh >> /var/log/save-logs-auto.log 2>&1
```

## Le script, commenté

```bash
#!/bin/bash
echo "===== $(date '+%F %T') - Save Backups Logs ====="


# Nom du nouveau dossier : la date et l'heure
DEST=/var/backups/logs-remote/$(date +%F_%H-%M-%S)
# Sauvegarder si c'est la première fois, ou si un fichier a changé depuis la dernière fois
if  [ ! -f /var/backups/logs-remote/.last_backup ] || [ -n "$(find /var/log/remote -newer /var/backups/logs-remote/.last_backup)" ]; then
	echo "Changement détecté sur logs-remote, sauvegarde en cours"
	# Copier tout le contenu, sous-dossiers compris
	cp -r /var/log/remote/. $DEST
	# Donner le dossier au groupe adm
	chgrp adm $DEST
	# Droits : propriétaire tout, groupe lecture, autres rien ; SGID
	chmod 2750 $DEST
	# Mettre à jour le repère de dernière sauvegarde
	touch /var/backups/logs-remote/.last_backup
else
	echo "Aucun changement sur logs-remote, backup ignoré"
fi

# Nettoyage : garder les 5 plus récentes
COUNT=$(ls -1t /var/backups/logs-remote | wc -l)
if [ "$COUNT" -gt 5 ]; then
		ls -1t /var/backups/logs-remote/ | tail -n +6 | while read -r ancien; do
			rm -rf /var/backups/logs-remote/$ancien
		done
fi
```

## Les notions

| Écriture | Signification |
|---|---|
| `find ... -newer repère` | liste ce qui a été modifié après le fichier repère |
| `-n "..."` | vrai si le texte n'est pas vide |
| `cp -r source/. destination` | copie le contenu du dossier |
| `chmod 2750` | `rwx` / `r-x` / rien ; le 2 est le SGID : voir [[Chmod-Chown-Cours-Complet]] |

## Résultat obtenu

Lancé le 24/12/2026 : un changement est détecté, la sauvegarde est faite.

![Sauvegarde des logs](img/logs-sauvegarde.png)

Ensuite, 5 dossiers, dont le nouveau (10:26). Le nettoyage intégré fonctionne.

![Dossiers conservés](img/logs-dossiers.png)
