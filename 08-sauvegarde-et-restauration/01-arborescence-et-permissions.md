# Niveau 1 — Arborescence et permissions

## Objectif

Mettre en place la structure de dossiers qui accueillera les sauvegardes locales des dossiers d'entreprise (`/srv/entreprise/<departement>/`), avec des permissions calquées sur les groupes AD de chaque département, pour que chaque service ne puisse lire que sa propre sauvegarde.

## Création de l'arborescence

Sur Ubuntu-DC, création du dossier parent dans `/var/backups/` (cohérent avec les fichiers déjà présents comme `dpkg.status.0`) :

```
sudo mkdir -p /var/backups/entreprise/{direction,administration,commerciaux,informatique}
```

## Permissions du dossier parent

Premier blocage : impossible d'entrer dans `entreprise/` même en `sudo cd` (la commande `cd` n'existe pas en tant que binaire séparé, elle est interne au shell). Le vrai souci était un droit de traversée insuffisant sur le dossier parent.

Fix :
```
sudo chmod 775 entreprise/
```

## Groupe et SGID par sous-dossier

Chaque sous-dossier de département doit appartenir au groupe AD correspondant, avec le bit SGID pour que tout nouveau fichier copié dedans hérite automatiquement du bon groupe :

```
chgrp <groupe_departement> <dossier>
chmod 2750 <dossier>
```

### Blocage : `chgrp administration administration/` → "groupe invalide"

Le nom du groupe AD n'était pas résolu. Cause : la VM `WIN-AD-DC01` (contrôleur de domaine) était éteinte, donc `winbind` ne pouvait pas faire remonter les noms des groupes AD (vérifié via `wbinfo --ping-dc`, et `getent group <gid>` qui ne retournait rien).

Fix : utiliser directement les GID numériques (mappés par `idmap config ... backend = rid`), ce qui contourne complètement la résolution de nom :

```
chgrp 2001113 administration
chgrp 2001114 commerciaux
chgrp 2001115 direction
chgrp 2001116 informatique
```

## État final

Pour chaque dossier de département : `drwxr-s---`, groupe AD correct (par GID), SGID actif.

Vérification que le modèle de permissions fonctionne : un utilisateur (`admincyber`) non membre du groupe AD du département se voit bien refuser l'accès (`cd administration/` → Permission denied) — comportement attendu, pas un bug.

## Leçons apprises

- `chmod` sur le dossier parent conditionne l'accès à tout ce qu'il contient, même si les sous-dossiers ont les bonnes permissions.
- La résolution des noms de groupes AD dépend de `winbind`, qui dépend lui-même du contrôleur de domaine (`WIN-AD-DC01`) étant allumé. Utiliser les GID numériques permet de travailler même quand la VM AD est éteinte.
- Toujours vérifier avec `getent group <nom_ou_gid>` en cas de doute sur la résolution d'un groupe.
