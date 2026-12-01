# 08 — Sauvegarde et restauration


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
