---
tags: [TSSR, script, bash, cron, sauvegarde]
---

# clean-backups-received-from-dc.sh : nettoyer ce que Ubuntu-DC envoie

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

Évite que les sauvegardes reçues d'`Ubuntu-DC` s'accumulent : pour chacun des 4 services, il garde les 5 plus récentes.

- Machine : `Ubuntu-01`
- Emplacement : `/usr/local/bin/clean-backups-received-from-dc.sh`

## Les scripts liés

| Script | Rôle |
|---|---|
| [[transfert-vers-01]] | envoie les sauvegardes qu'il nettoie |
| [[clean-backups-received-from-01]] | le nettoyage de l'autre côté, sur `Ubuntu-DC` |

## Lancer à la main

Ce script **supprime** des données : instantané de la VM avant un essai.
```bash
sudo /usr/local/bin/clean-backups-received-from-dc.sh
```

## Automatisation (crontab de root)

```text
10 * * * * /usr/local/bin/clean-backups-received-from-dc.sh >> /var/log/clean-backups-received-from-dc.log 2>&1
```

## Le script, commenté

```bash
#!/bin/bash
echo "===== $(date '+%F %T') - nettoyage dossiers backup receive from DC ====="

# Le même nettoyage pour chacun des 4 services
for DEPT in commerciaux administration direction informatique; do

    # Compter les sauvegardes du service
    COUNT=$(ls -1t /var/backups/received-from-dc/$DEPT/ | wc -l)
    if [ "$COUNT" -gt 5 ]; then
        # Du plus récent au plus ancien, à partir du 6e
        ls -1t /var/backups/received-from-dc/$DEPT/ | tail -n +6 | while read -r ancien; do
            # Suppression définitive, sans confirmation
            rm -rf /var/backups/received-from-dc/$DEPT/$ancien
            echo "[$DEPT]=== dossier nettoyé ==="
        done
    else
        echo "[$DEPT]=== rien à supprimer ==="
    fi
done
```

## Les notions

| Écriture | Signification |
|---|---|
| `for ... ; do ... done` | boucle sur les 4 services |
| `ls -1t` | un nom par ligne, du plus récent au plus ancien |
| `tail -n +6` | affiche à partir de la 6e ligne |
| `rm -rf` | supprime, dossiers compris, sans demander |

## Résultat obtenu

Lancé le 24/12/2026 : rien à supprimer pour `commerciaux` et `administration`, nettoyage pour `direction` et `informatique`.

![Nettoyage](img/clean-dc-execution.png)

Le message « dossier nettoyé » ne dit pas quel dossier a été supprimé : amélioration possible.
