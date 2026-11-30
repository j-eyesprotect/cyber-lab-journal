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

## Niveau 2 — script minimal (copie + durcissement des permissions)

Première version fonctionnelle : copie simple des 4 départements, sans condition ni rotation, avec re-application du groupe/SGID après chaque copie (pour ne pas dépendre de l'état antérieur du dossier de destination).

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

## Niveau 3 — condition "a changé depuis le dernier backup ?"

Piège identifié : comparer uniquement la date de modification du **dossier** source ne suffit pas — cette date ne change que si un fichier est ajouté/supprimé dedans, pas si le contenu d'un fichier existant est modifié. Solution retenue : un fichier marqueur `.last_backup` par département, comparé via `find -newer` (qui regarde la date de chaque fichier individuellement, pas juste celle du dossier).

Deuxième piège (premier lancement) : si le fichier marqueur n'existe pas encore, `find -newer` échoue et la condition croit à tort qu'il n'y a rien de nouveau. Fix : tester d'abord l'existence du marqueur (`! -f`) avec un OU logique (`||`) — si le marqueur n'existe pas, le backup se déclenche directement sans même interroger `find`.

```bash
#!/bin/bash
echo "===== Sauvegarde régulière dossiers entreprise ====="

if [ ! -f /var/backups/entreprise/direction/.last_backup ] || [ -n "$(find /srv/entreprise/direction -newer /var/backups/entreprise/direction/.last_backup)" ]; then
    echo "Changement détecté sur direction, sauvegarde en cours"
    cp -r /srv/entreprise/direction/. /var/backups/entreprise/direction
    chgrp 2001115 /var/backups/entreprise/direction
    chmod 2750 /var/backups/entreprise/direction
    touch /var/backups/entreprise/direction/.last_backup
else
    echo "Aucun changement sur direction, backup ignoré"
fi

if [ ! -f /var/backups/entreprise/administration/.last_backup ] || [ -n "$(find /srv/entreprise/administration -newer /var/backups/entreprise/administration/.last_backup)" ]; then
    echo "Changement détecté sur administration, sauvegarde en cours"
    cp -r /srv/entreprise/administration/. /var/backups/entreprise/administration
    chgrp 2001113 /var/backups/entreprise/administration
    chmod 2750 /var/backups/entreprise/administration
    touch /var/backups/entreprise/administration/.last_backup
else
    echo "Aucun changement sur administration, backup ignoré"
fi

if [ ! -f /var/backups/entreprise/commerciaux/.last_backup ] || [ -n "$(find /srv/entreprise/commerciaux -newer /var/backups/entreprise/commerciaux/.last_backup)" ]; then
    echo "Changement détecté sur commerciaux, sauvegarde en cours"
    cp -r /srv/entreprise/commerciaux/. /var/backups/entreprise/commerciaux
    chgrp 2001114 /var/backups/entreprise/commerciaux
    chmod 2750 /var/backups/entreprise/commerciaux
    touch /var/backups/entreprise/commerciaux/.last_backup
else
    echo "Aucun changement sur commerciaux, backup ignoré"
fi

if [ ! -f /var/backups/entreprise/informatique/.last_backup ] || [ -n "$(find /srv/entreprise/informatique -newer /var/backups/entreprise/informatique/.last_backup)" ]; then
    echo "Changement détecté sur informatique, sauvegarde en cours"
    cp -r /srv/entreprise/informatique/. /var/backups/entreprise/informatique
    chgrp 2001116 /var/backups/entreprise/informatique
    chmod 2750 /var/backups/entreprise/informatique
    touch /var/backups/entreprise/informatique/.last_backup
else
    echo "Aucun changement sur informatique, backup ignoré"
fi
```

## Leçons apprises

- `cp -r source dest` : si `dest` existe déjà, `cp` copie `source` **à l'intérieur** de `dest` (dossier imbriqué en double). Pour copier le contenu directement dans un dossier de destination déjà créé, utiliser `source/.` (le `/.` signifie "le contenu de ce dossier").
- `chown`/`chgrp` acceptent un UID/GID numérique directement, utile quand la résolution de nom via `winbind` échoue (par exemple si le contrôleur de domaine `WIN-AD-DC01` est éteint — scripts perso de start/stop winbind pour la performance, à retrouver).
- `wbinfo --ping-dc` : diagnostic pour vérifier si winbind arrive à joindre le contrôleur de domaine (différent d'un simple ping réseau).
- La date de modification d'un **dossier** ne reflète pas les changements de **contenu** des fichiers qu'il contient — seulement les ajouts/suppressions directs. Pour détecter un vrai changement, comparer les fichiers individuellement avec `find -newer`.
- `find -newer <fichier>` échoue si `<fichier>` n'existe pas — toujours prévoir le cas du premier lancement (`[ ! -f marqueur ] ||` avant la condition `find`).

## Prochaines étapes

- Niveau 4 : rotation (max 5 versions, suppression de la plus ancienne)
- Niveau 5 : automatisation via `cron` (toutes les heures, en root)
- Phase B : même logique sur `Ubuntu-01`
- Phase C : authentification SSH clé-à-clé entre les deux VM + export `rsync`
- Phase D : test de restauration réel (casser un fichier, restaurer, revalider l'accès Samba)
