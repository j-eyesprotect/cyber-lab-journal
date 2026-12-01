# Niveau 5 — Automatisation avec cron

## Objectif

Jusqu'ici, le script `save-backups-entreprise.sh` (niveaux 2 à 4) devait être lancé à la main (`sudo bash save-backups-entreprise.sh`). Le niveau 5 automatise ce lancement : le script tourne tout seul, à intervalle régulier, sans surveillance.

## Qu'est-ce que cron ?

`cron` est le service qui exécute des commandes automatiquement à des horaires planifiés. Chaque utilisateur du système possède son propre fichier de tâches planifiées (appelé **crontab**) — pas un fichier par tâche, mais **un seul fichier par utilisateur**, dans lequel chaque ligne représente une tâche différente.

Comme notre script a besoin des droits root pour fonctionner (accès aux dossiers `/srv/entreprise/*` et `/var/backups/entreprise/*` avec changement de groupe/permissions), c'est le crontab de **root** qu'il faut modifier, pas celui de l'utilisateur normal (`admincyber`).

## Étape 1 — Ouvrir le crontab de root

```bash
sudo crontab -e
```

`crontab` est le programme qui gère les tâches planifiées. L'option `-e` ("edit") ouvre le fichier dans un éditeur de texte (Nano ici). Le `sudo` est indispensable : sans lui, on éditerait le crontab de l'utilisateur courant (`admincyber`), pas celui de root.

## Étape 2 — Comprendre le format d'une ligne cron

Le fichier contient un rappel en commentaire :
```
# m h  dom mon dow   command
```

Six champs, dans l'ordre :
- **m** (minute) : 0 à 59
- **h** (heure) : 0 à 23
- **dom** (jour du mois) : 1 à 31
- **mon** (mois) : 1 à 12
- **dow** (jour de la semaine) : 0 à 7 (dimanche = 0 ou 7)
- **command** : la commande à exécuter

Le symbole `*` dans un champ signifie "à chaque valeur possible", c'est-à-dire qu'on ne restreint pas ce champ.

## Étape 3 — Écrire la ligne pour notre script

```
0 * * * * /usr/local/bin/save-backups-entreprise.sh
```

- `0` (minute) → exactement à la minute 0
- `*` (heure) → n'importe quelle heure
- `*` (jour du mois), `*` (mois), `*` (jour de semaine) → aucune restriction

Résultat : le script s'exécute **à la minute 0 de chaque heure**, tous les jours, tous les mois — donc toutes les heures pile (8h00, 9h00, 10h00…).

Le chemin du script doit être **absolu** (`/usr/local/bin/save-backups-entreprise.sh`), jamais relatif — cron n'a pas le même environnement qu'un terminal interactif, et ne connaît pas le répertoire courant de l'utilisateur.

## Étape 4 — Sauvegarder et vérifier

Sauvegarde/quitte Nano comme d'habitude (`Ctrl+O`, `Entrée`, `Ctrl+X`). Le terminal confirme avec :
```
crontab: installing new crontab
```

Pour vérifier que la ligne est bien enregistrée, sans rouvrir l'éditeur :
```
sudo crontab -l
```
(`-l` = "list") — affiche tout le contenu du crontab de root, y compris la nouvelle ligne tout en bas.

## Points à retenir

- **Un seul fichier par utilisateur** : pas de nom individuel par tâche, juste une ligne de plus à chaque nouvelle tâche planifiée dans ce même fichier.
- **`crontab -e` sans `sudo`** modifierait le crontab de l'utilisateur connecté (`admincyber`), pas celui de root — toujours vérifier qui doit exécuter la tâche avant de choisir avec ou sans `sudo`.
- **Chemins absolus obligatoires** dans le script et dans la commande cron.
- Physiquement, le fichier est stocké dans `/var/spool/cron/crontabs/root`, mais on ne le modifie jamais directement à cet endroit — toujours passer par `crontab -e`/`crontab -l`.

## Prochaines étapes

- Phase B : même logique (script + rotation + cron) sur `Ubuntu-01`.
- Phase C : authentification SSH clé-à-clé entre les deux VM + export `rsync`.
- Phase D : test de restauration réel.
