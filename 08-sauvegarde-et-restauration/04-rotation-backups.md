# Niveau 4 — Rotation des sauvegardes (max 5 versions)

## Objectif

Les niveaux 2 et 3 écrasaient toujours la même destination (`/var/backups/entreprise/<dept>/`) : il n'existait donc qu'**une seule version** de la sauvegarde, sans historique pour revenir en arrière en cas de corruption ou d'erreur. Le niveau 4 introduit plusieurs versions datées par département, avec suppression automatique de la plus ancienne au-delà de 5 versions conservées.

## Changement de stratégie

Au lieu d'écraser toujours le même dossier, chaque département garde un dossier **stable** (celui déjà créé au niveau 1, ex. `direction/`), et chaque exécution du script y crée un **sous-dossier horodaté** (ex. `direction/2026-12-01_09-15-00/`). Le fichier marqueur `.last_backup` reste directement dans le dossier stable, à côté des sous-dossiers datés — jamais à l'intérieur d'un sous-dossier qui pourrait être supprimé par la rotation.

## Nouvelles notions utilisées

- **`date +%F_%H-%M-%S`** : génère la date/heure actuelle au format `AAAA-MM-JJ_HH-MM-SS`, utilisé pour nommer chaque version de façon unique.
- **Variables Bash** (`NOM=valeur`, puis `$NOM` pour la lire) : utilisées pour stocker une fois le chemin de destination (`DEST`) et le nombre de versions existantes (`COUNT`), au lieu de recalculer/réécrire la même chose plusieurs fois.
- **`ls -1t`** : liste le contenu d'un dossier, une entrée par ligne, trié du plus récent au plus ancien.
- **`wc -l`** : compte le nombre de lignes reçues en entrée — combiné à `ls -1t`, ça donne le nombre de versions existantes.
- **`tail -n +6`** : affiche à partir de la 6ᵉ ligne jusqu'à la fin. Appliqué à une liste triée du plus récent au plus ancien, ça isole précisément les versions en trop (au-delà des 5 à garder).
- **`while read -r var; do ... done`** : boucle qui traite une par une les lignes reçues d'une commande précédente (ici, la liste des versions à supprimer).
- **`rm -rf`** : supprime récursivement et sans confirmation le dossier passé en argument.

## Le script complet (4 départements)

```bash
#!/bin/bash
echo "===== Sauvegarde régulière dossiers entreprise ====="

DEST1=/var/backups/entreprise/direction/$(date +%F_%H-%M-%S)
if [ ! -f /var/backups/entreprise/direction/.last_backup ] || [ -n "$(find /srv/entreprise/direction -newer /var/backups/entreprise/direction/.last_backup)" ]; then
    echo "Changement détecté sur direction, sauvegarde en cours"
    cp -r /srv/entreprise/direction/. $DEST1
    chgrp 2001115 $DEST1
    chmod 2750 $DEST1
    touch /var/backups/entreprise/direction/.last_backup
else
    echo "Aucun changement sur direction, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/entreprise/direction/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
    ls -1t /var/backups/entreprise/direction/ | tail -n +6 | while read -r ancien; do
        rm -rf /var/backups/entreprise/direction/$ancien
    done
fi

DEST2=/var/backups/entreprise/administration/$(date +%F_%H-%M-%S)
if [ ! -f /var/backups/entreprise/administration/.last_backup ] || [ -n "$(find /srv/entreprise/administration -newer /var/backups/entreprise/administration/.last_backup)" ]; then
    echo "Changement détecté sur administration, sauvegarde en cours"
    cp -r /srv/entreprise/administration/. $DEST2
    chgrp 2001113 $DEST2
    chmod 2750 $DEST2
    touch /var/backups/entreprise/administration/.last_backup
else
    echo "Aucun changement sur administration, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/entreprise/administration/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
    ls -1t /var/backups/entreprise/administration/ | tail -n +6 | while read -r ancien; do
        rm -rf /var/backups/entreprise/administration/$ancien
    done
fi

DEST3=/var/backups/entreprise/commerciaux/$(date +%F_%H-%M-%S)
if [ ! -f /var/backups/entreprise/commerciaux/.last_backup ] || [ -n "$(find /srv/entreprise/commerciaux -newer /var/backups/entreprise/commerciaux/.last_backup)" ]; then
    echo "Changement détecté sur commerciaux, sauvegarde en cours"
    cp -r /srv/entreprise/commerciaux/. $DEST3
    chgrp 2001114 $DEST3
    chmod 2750 $DEST3
    touch /var/backups/entreprise/commerciaux/.last_backup
else
    echo "Aucun changement sur commerciaux, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/entreprise/commerciaux/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
    ls -1t /var/backups/entreprise/commerciaux/ | tail -n +6 | while read -r ancien; do
        rm -rf /var/backups/entreprise/commerciaux/$ancien
    done
fi

DEST4=/var/backups/entreprise/informatique/$(date +%F_%H-%M-%S)
if [ ! -f /var/backups/entreprise/informatique/.last_backup ] || [ -n "$(find /srv/entreprise/informatique -newer /var/backups/entreprise/informatique/.last_backup)" ]; then
    echo "Changement détecté sur informatique, sauvegarde en cours"
    cp -r /srv/entreprise/informatique/. $DEST4
    chgrp 2001116 $DEST4
    chmod 2750 $DEST4
    touch /var/backups/entreprise/informatique/.last_backup
else
    echo "Aucun changement sur informatique, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/entreprise/informatique/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
    ls -1t /var/backups/entreprise/informatique/ | tail -n +6 | while read -r ancien; do
        rm -rf /var/backups/entreprise/informatique/$ancien
    done
fi
```

## Détail du bloc pour un département (exemple : direction)

1. **`DEST1=/var/backups/entreprise/direction/$(date +%F_%H-%M-%S)`** — construit le chemin du sous-dossier de la prochaine version, horodaté, à l'intérieur du dossier stable `direction/`.
2. **Bloc `if`/`else` de sauvegarde** (logique du niveau 3, inchangée) — ne copie que si quelque chose a changé depuis le dernier passage, en comparant via `find -newer` sur le marqueur `.last_backup`.
3. **`cp -r .../. $DEST1`** — copie les fichiers directement dans le nouveau sous-dossier horodaté (`cp -r` crée ce sous-dossier automatiquement puisqu'il n'existe pas encore).
4. **`chgrp`/`chmod 2750`** — applique les bonnes permissions sur ce nouveau sous-dossier.
5. **`touch .../direction/.last_backup`** — met à jour le marqueur, toujours au même endroit stable, jamais affecté par la rotation.
6. **`COUNT=$(ls -1t .../direction/ | wc -l)`** — recompte le nombre de versions existantes dans `direction/`, après la sauvegarde éventuelle.
7. **Bloc `if [ "$COUNT" -gt 5 ]`** — si on dépasse 5 versions : reliste les sous-dossiers triés (plus récent → plus ancien), ignore les 5 premiers avec `tail -n +6`, et supprime un par un (`while` + `rm -rf`) tous ceux qui restent (les plus anciens, en trop).

## Pièges et points de vigilance

- Le fichier marqueur `.last_backup` doit impérativement rester dans le dossier **stable** (`direction/`), jamais dans un sous-dossier horodaté — sinon il serait supprimé par la rotation, et la détection de changement casserait au backup suivant.
- `ls` sans l'option `-a` n'affiche jamais les fichiers cachés (ceux commençant par un point) : `.last_backup` n'apparaît donc jamais dans les listes utilisées pour compter/trier les versions, pas besoin de le filtrer explicitement.
- Attention à bien répéter le **bon nom de dossier** sur toutes les lignes de chaque bloc (chemin source, chemin de destination, nom de groupe) — une faute de frappe sur un seul des chemins (ex. dans la ligne `COUNT=...`) ferait échouer silencieusement le comptage pour ce département sans bloquer le reste du script.
- Les variables (`DEST1`-`DEST4`, `COUNT`) n'ont pas besoin d'être déclarées toutes en haut du script : elles sont placées juste avant le bloc qui les utilise, pour que chaque département reste autonome et lisible d'un bloc.

## Prochaines étapes

- Niveau 5 : automatisation via `cron`.
- Phase B : même logique sur `Ubuntu-01`.
- Phase C : authentification SSH clé-à-clé entre les deux VM + export `rsync`.
- Phase D : test de restauration réel.
