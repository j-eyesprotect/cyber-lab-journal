# 08 — Sauvegarde et restauration

## Objectif

Phase 6 de la feuille de route TSSR : mettre en place des sauvegardes réellement testées en restauration (une sauvegarde jamais restaurée ne compte pour rien en conditions réelles de SOC/sysadmin).

## Architecture retenue

Faute de disque supplémentaire dans le labo, sauvegarde croisée entre `Ubuntu-DC` et `Ubuntu-01` : chaque machine conserve une copie locale de ses fichiers sensibles, puis exportera une copie vers l'autre (à venir : SSH clé-à-clé + rsync).

Périmètre de données sauvegardées sur `Ubuntu-DC` :
- `/srv/entreprise/` (4 départements)
- Configs critiques : `/etc/samba/`, `/etc/sssd/`, `/etc/netplan/`

Sur `Ubuntu-01` (prévu) : `/etc/rsyslog.d/`, `/etc/logrotate.d/`

## Structure du dossier de backup local

`/var/backups/entreprise/<departement>/` — un sous-dossier par département, avec :
- propriétaire `root`, groupe = même groupe que le dossier source (groupe AD, résolu via winbind)
- bit SGID posé (les nouveaux fichiers héritent automatiquement du bon groupe)
- mode `2750` : lecture + traversée pour le groupe (consultation uniquement, pas d'écriture), rien du tout pour "autres"

## Script de sauvegarde (version actuelle)

```bash
#!/bin/bash
echo "===== Sauvegarde régulière dossiers entreprise ====="

cp -r /srv/entreprise/direction/. /var/backups/entreprise/direction
chgrp 2001115 /var/backups/entreprise/direction
chmod 2750 /var/backups/entreprise/direction

cp -r /srv/entreprise/administration/. /var/backups/entreprise/administration
chgrp 2001113 /var/backups/entreprise/administration
chmod 2750 /var/backups/entreprise/administration

cp -r /srv/entreprise/commerciaux/. /var/backups/entreprise/commerciaux
chgrp 2001114 /var/backups/entreprise/commerciaux
chmod 2750 /var/backups/entreprise/commerciaux

cp -r /srv/entreprise/informatique/. /var/backups/entreprise/informatique
chgrp 2001116 /var/backups/entreprise/informatique
chmod 2750 /var/backups/entreprise/informatique
```

Le `chgrp`/`chmod` sont reposés après chaque copie, volontairement : un script d'automatisation ne doit jamais supposer que l'état d'avant est garanti (si le dossier de destination est recréé pour une raison X, les permissions seraient perdues sans ce filet de sécurité).

## Leçons apprises

- `cp -r source dest` : si `dest` existe déjà, `cp` copie `source` **à l'intérieur** de `dest` (dossier imbriqué en double). Pour copier le contenu directement dans un dossier de destination déjà créé, utiliser `source/.` (le `/.` signifie "le contenu de ce dossier").
- `chown`/`chgrp` acceptent un UID/GID numérique directement, utile quand la résolution de nom via `winbind` échoue (par exemple si le contrôleur de domaine `WIN-AD-DC01` est éteint — scripts perso de start/stop winbind pour la performance, à retrouver).
- `wbinfo --ping-dc` : diagnostic pour vérifier si winbind arrive à joindre le contrôleur de domaine (différent d'un simple ping réseau).

## Prochaines étapes

- Niveau 3 : condition "a changé depuis le dernier backup ?" avant de recopier
- Niveau 4 : rotation (max 5 versions, suppression de la plus ancienne)
- Niveau 5 : automatisation via `cron` (toutes les heures, en root)
- Phase B : même logique sur `Ubuntu-01`
- Phase C : authentification SSH clé-à-clé entre les deux VM + export `rsync`
- Phase D : test de restauration réel (casser un fichier, restaurer, revalider l'accès Samba)
