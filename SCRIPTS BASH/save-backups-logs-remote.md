---
tags: [TSSR, script, bash, cron, ssh, logs, sauvegarde]
---

# save-backups-logs-remote.sh : envoyer les sauvegardes de logs au DC

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

Envoie les sauvegardes de logs vers `Ubuntu-DC`, pour en avoir une copie sur une autre machine. C'est le sens inverse de [[transfert-vers-01]].

- Machine : `Ubuntu-01`
- Emplacement : `/usr/local/bin/save-backups-logs-remote.sh`

## La chaîne des logs

| Ordre | Script | Machine | Quand | Rôle |
|---|---|---|---|---|
| 1 | [[save-logs-auto]] | `Ubuntu-01` | chaque heure à :00 | sauvegarde les logs s'ils ont changé, en garde 5 |
| 2 | [[save-backups-logs-remote]] | `Ubuntu-01` | chaque heure à :05 | envoie ces sauvegardes à `Ubuntu-DC` |
| 3 | [[clean-backups-received-from-01]] | `Ubuntu-DC` | chaque heure à :10 | nettoie ce qui est reçu |

## Lancer à la main

`Ubuntu-DC` doit être allumée.
```bash
sudo /usr/local/bin/save-backups-logs-remote.sh
```

## Automatisation (crontab de root)

```text
5 * * * * /usr/local/bin/save-backups-logs-remote.sh >> /var/log/save-backups-logs-remote.log 2>&1
```

## Le script, commenté

```bash
#!/bin/bash
echo "===== $(date '+%F %T') - Transfert de sauvegarde automatisé vers Ubuntu-DC ====="

# La sauvegarde la plus récente (les noms sont des dates)
DERNIER=$(ls -1 /var/backups/logs-remote | grep -E '^[0-9]{4}-' | tail -n 1)
# Repère du dernier envoi réussi
MARKER=/var/backups/logs-remote/.last_sent
SRC=/var/backups/logs-remote/$DERNIER

# Envoyer seulement s'il y a du nouveau
if [ ! -f "$MARKER" ] || [ "$SRC" -nt "$MARKER" ]; then
    echo "Nouveau backup détecté : $DERNIER"
    # Copie par SSH avec la clé dédiée vers le compte backupsync
    if rsync -av -e "ssh -i /root/.ssh/backupsync_to_dc" /var/backups/logs-remote/ backupsync@ubuntu-dc:logs-remote/; then
        # Le repère n'est mis à jour que si la copie réussit
        touch "$MARKER"
        echo "Transfert réussi"
    else
        echo "Connexion à ubuntu-dc impossible, transfert ignoré"
    fi
else
    echo "Aucun nouveau backup à transférer"
fi
```

## Les notions

| Écriture | Signification |
|---|---|
| `grep -E '^[0-9]{4}-'` | garde les noms qui commencent par une année |
| `fichier1 -nt fichier2` | plus récent que |
| `rsync -av` | copie seulement ce qui manque ou a changé, et l'affiche |
| `-e "ssh -i clé"` | passe par SSH avec cette clé |

## Résultat obtenu

Lancé le 24/12/2026 : envoi réussi. `rsync` n'envoie que la nouvelle sauvegarde et les deux fichiers repères (environ 1,1 Mo).

![Envoi des logs](img/logs-envoi.png)

## À savoir

`rsync` est lancé sans `--delete` : quand `Ubuntu-01` supprime une ancienne sauvegarde, `Ubuntu-DC` la conserve. Les dossiers déjà supprimés sur `Ubuntu-01` ne peuvent plus être renvoyés.
