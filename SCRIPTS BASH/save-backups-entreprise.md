---
tags: [TSSR, script, bash, cron, sauvegarde]
---

# save-backups-entreprise.sh : sauvegarder les dossiers de l'entreprise

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

Copie les dossiers des 4 services dans `/var/backups/entreprise/`, **seulement s'ils ont changé**, et garde les 5 dernières sauvegardes de chacun.

- Machine : `Ubuntu-DC`
- Emplacement : `/usr/local/bin/save-backups-entreprise.sh`
- Copie dans le Vault : `Scripts/ubuntu-dc/`

## La chaîne complète

| Ordre | Script | Quand | Rôle |
|---|---|---|---|
| 1 | [[simulation-activité-entreprise]] | toutes les 5 min | fait changer les dossiers |
| 2 | [[save-backups-entreprise]] | chaque heure à :00 | sauvegarde ce qui a changé |
| 3 | [[transfert-vers-01]] | chaque heure à :05 | `Ubuntu-DC` envoie une copie à `Ubuntu-01` |

## Lancer à la main

```bash
sudo /usr/local/bin/save-backups-entreprise.sh
```
Il supprime les sauvegardes au-delà de 5 : prendre un instantané avant de le tester.

## Automatisation (crontab de root)

```text
0 * * * * /usr/local/bin/save-backups-entreprise.sh >> /var/log/save-backups-entreprise.log 2>&1
```

## Le script, commenté

Le même bloc est répété pour chaque service. Voici celui de la direction :

```bash
# Dossier de destination, nommé avec la date et l'heure
DEST1=/var/backups/entreprise/direction/$(date +%F_%H-%M-%S)
# Sauvegarder si c'est la première fois, OU si quelque chose a changé depuis le dernier repère
if [ ! -f /var/backups/entreprise/direction/.last_backup ] || [ -n "$(find /srv/entreprise/direction -newer /var/backups/entreprise/direction/.last_backup)" ]; then
    echo "Changement détecté sur direction, sauvegarde en cours"
    cp -r /srv/entreprise/direction/. $DEST1 
    chgrp 2001115 $DEST1
    chmod 2750 $DEST1
    touch /var/backups/entreprise/direction/.last_backup
else
    echo "Aucun changement sur direction, backup ignoré"
fi

# Compter les sauvegardes, et supprimer tout ce qui dépasse les 5 plus récentes
COUNT=$(ls -1t /var/backups/entreprise/direction/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
    ls -1t /var/backups/entreprise/direction/ | tail -n +6 | while read -r ancien; do
        rm -rf /var/backups/entreprise/direction/$ancien
    done
fi
```

## Les notions

| Écriture | Signification |
|---|---|
| `! -f fichier` | le fichier n'existe pas |
| `find dossier -newer fichier` | ce qui est plus récent que le fichier repère |
| `touch .last_backup` | met le repère à l'heure actuelle |
| `cp -r source/. destination` | copie tout le contenu, sous-dossiers compris |
| `chgrp` et `chmod 2750` | groupe du service en lecture, SGID, rien pour les autres |
| `ls -1t \| tail -n +6` | liste du plus récent au plus ancien, à partir du 6e |

## Résultat obtenu (24/12/2026)

Avant, 5 sauvegardes, la plus ancienne du 23/12 à 14:00 :

![Avant](img/save-backups-avant.png)

Exécution : changement détecté sur les 4 services.

![Exécution](img/save-backups-execution.png)

Après : la sauvegarde de 09:42 est apparue, celle du 23/12 à 14:00 a été supprimée.

![Après](img/save-backups-apres.png)

## Limites à connaître

- Le repère est mis à jour même si la copie échoue.
- Le même bloc est écrit 4 fois : une boucle, comme dans [[transfert-vers-01]], raccourcirait le script.
