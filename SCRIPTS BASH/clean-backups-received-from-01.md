---
tags: [TSSR, script, bash, cron, sauvegarde]
---

# clean-backups-received-from-01.sh : nettoyer ce que Ubuntu-01 envoie

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

Évite que le dossier qui reçoit les fichiers d'`Ubuntu-01` grossisse sans fin : il garde les **5 éléments les plus récents** et supprime les autres.

- Machine : `Ubuntu-DC`
- Emplacement : `/usr/local/bin/clean-backups-received-from-01.sh`
- Dossier nettoyé : `/var/backups/received-from-01/logs-remote/`

## Les scripts liés

| Script | Rôle |
|---|---|
| [[transfert-vers-01]] | sens inverse : `Ubuntu-DC` envoie ses sauvegardes à `Ubuntu-01` |
| [[clean-backups-received-from-dc]] | le nettoyage équivalent, sur `Ubuntu-01` |
| [[save-logs-auto]] | crée les sauvegardes de logs sur `Ubuntu-01` |
| [[save-backups-logs-remote]] | les envoie dans le dossier nettoyé ici |

## Lancer à la main

Ce script **supprime** des données : instantané de la VM avant un essai.

```bash
sudo ls -l /var/backups/received-from-01/logs-remote/
sudo /usr/local/bin/clean-backups-received-from-01.sh
```

## Automatisation (crontab de root)

```text
10 * * * * /usr/local/bin/clean-backups-received-from-01.sh >> /var/log/clean-backups-received-from-01.log 2>&1
```

## Le script, commenté

```bash
#!/bin/bash
echo "===== $(date '+%F %T') - nettoyage dossiers backup receive from 01 ====="

# Compter les sauvegardes de logs reçues
COUNT=$(ls -1t /var/backups/received-from-01/logs-remote/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
    # Trier du plus récent au plus ancien, et prendre à partir du 6e
    ls -1t /var/backups/received-from-01/logs-remote/ | tail -n +6 | while read -r ancien; do
        # Suppression définitive, sans confirmation
        rm -rf /var/backups/received-from-01/logs-remote/$ancien
        echo "=== dossier nettoyé : $ancien ==="
    done
else
    echo "=== rien à supprimer ==="
fi
```

## Les notions

| Écriture | Signification |
|---|---|
| `ls -1t` | un nom par ligne, du plus récent au plus ancien |
| `wc -l` | compte les lignes |
| `-gt 5` | plus grand que 5 (greater than) |
| `tail -n +6` | affiche à partir de la 6e ligne |
| `while read -r ancien` | répète le bloc pour chaque ligne reçue |
| `rm -rf` | supprime, dossiers compris, sans demander |

## Résultat obtenu (24/12/2026)

39 dossiers supprimés, les 5 plus récents conservés :

![Nettoyage après correction](img/clean-01-corrige.png)

## Correction du 24/12/2026

La première version comptait les éléments directement dans `received-from-01/` : `logs-remote` et `test-rsync.txt`, soit 2. Elle ne supprimait donc jamais rien, sans afficher d'erreur.

![Ancien contenu du dossier](img/clean-01-avant.png)

![Ancienne exécution](img/clean-01-execution.png)

Les sauvegardes datées sont **un étage plus bas**, dans `logs-remote/`. Ajouter ce nom dans les trois chemins a corrigé le problème.

À retenir : un script qui s'exécute sans erreur ne fait pas forcément son travail. On vérifie le résultat.
