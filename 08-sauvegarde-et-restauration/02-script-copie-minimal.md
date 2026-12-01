# Niveau 2 — Script de copie minimal

## Objectif

Passer de l'arborescence/permissions statiques (niveau 1) à un vrai script automatisé qui copie les fichiers depuis `/srv/entreprise/<departement>/` vers le dossier de backup `/var/backups/entreprise/<departement>/`.

À ce niveau, le script est volontairement minimal : il copie **à chaque exécution**, sans condition sur un éventuel changement (la condition arrive au niveau 3).

## Le script

```bash
#!/bin/bash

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

## Bugs rencontrés et corrections

### 1. Le piège du `cp -r source dest`

Quand le dossier de destination existe déjà, `cp -r /srv/entreprise/commerciaux /var/backups/entreprise/commerciaux` copie le dossier source **dans** la destination, créant un sous-dossier imbriqué `commerciaux/commerciaux/`.

Fix : copier le **contenu** du dossier source avec la notation `source/.` (le point), pas le dossier lui-même :
```
cp -r /srv/entreprise/commerciaux/. /var/backups/entreprise/commerciaux
```

### 2. Perte du groupe et du SGID après exécution

Après avoir relancé le script, les dossiers de backup se retrouvaient en `root:root`, sans SGID, alors qu'ils avaient été configurés manuellement au niveau 1.

Cause : le dossier de destination avait été supprimé entièrement avant de retester, donc `cp` le recréait avec les permissions par défaut de root, écrasant la configuration manuelle.

Fix retenu : rendre le script **auto-réparateur (idempotent)** en réappliquant systématiquement `chgrp` et `chmod 2750` après chaque `cp`, à chaque exécution, plutôt que de compter sur des permissions déjà en place.

## Leçons apprises

- `cp -r source dest` et `cp -r source/. dest` ne donnent pas le même résultat si `dest` existe déjà.
- Un script de sauvegarde ne doit jamais supposer que l'état du dossier de destination est stable : il doit remettre en place les permissions à chaque exécution.

## Prochaine étape

Niveau 3 : ajouter une condition pour ne copier que si quelque chose a réellement changé (marqueur `.last_backup` + `find -newer`).
