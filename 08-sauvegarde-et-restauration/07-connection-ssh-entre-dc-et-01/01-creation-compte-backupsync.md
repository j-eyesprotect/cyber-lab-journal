# Phase C - Compte dédié "backupsync" et permissions

## Contexte

Les phases A (Ubuntu-DC) et B (Ubuntu-01) sauvegardent chaque serveur en local, sur lui-même. Le but de la phase C est que chaque serveur envoie *aussi* une copie de sa sauvegarde sur l'autre machine, pour ne pas dépendre d'un seul disque : DC devient le "coffre externe" de 01, et inversement.

Cet échange se fera via SSH. Avant de créer la moindre clé, une question de sécurité se pose : **avec quel compte utilisateur va-t-on se connecter d'une machine à l'autre ?**

## Pourquoi pas root

Le cronjob qui fait tourner les sauvegardes locales s'exécute en tant que `root` (via `sudo crontab -e`). Il serait donc tentant de réutiliser `root` pour la connexion SSH entre les deux machines. C'est une mauvaise idée :

- `root` a tous les droits sur un système. Si la clé privée SSH est un jour compromise (vol de disque, erreur de manipulation, script compromis), l'attaquant obtient un accès total et immédiat à la machine distante.
- Le principe de sécurité violé ici est le **principe du moindre privilège** : un compte ne doit avoir que les droits strictement nécessaires à sa tâche. Ici, la tâche réelle est "déposer des fichiers dans un dossier de sauvegarde précis", ce qui ne nécessite pas d'être root.
- Une clé SSH automatisée (sans passphrase, car personne n'est là pour la taper au moment du cron) est déjà un facteur de risque en soi. La combiner avec un accès root serait le pire des deux mondes.
- C'est pour cette raison que les guides de durcissement (CIS Benchmark, ANSSI, etc.) recommandent de désactiver la connexion SSH en root (`PermitRootLogin no`).

## Décision retenue

Un compte dédié non-root, **`backupsync`**, créé sur chaque machine, dont le seul rôle est de recevoir les fichiers de sauvegarde envoyés par l'autre serveur. Objectif : même si la clé privée fuit un jour, l'attaquant n'hérite que des droits de `backupsync` (un compte sans privilège particulier), pas d'un accès root.

Ce qu'une entreprise ajouterait en plus pour une sécurité maximale (hors scope ici, pour ne pas sur-ingénierer un labo) : gestion centralisée des secrets (coffre-fort de type Vault), rotation périodique des clés, restriction par IP source combinée à une commande forcée (voir `02-cles-ssh-connexion.md` pour la partie commande forcée, mise en place dans ce labo).

## Création du compte, sur Ubuntu-DC et Ubuntu-01

```bash
sudo adduser --disabled-password --gecos "" backupsync
```

- `adduser` : crée l'utilisateur et son dossier personnel automatiquement.
- `--disabled-password` : verrouille le mot de passe du compte. Seule l'authentification par clé SSH sera possible, aucune connexion par mot de passe.
- `--gecos ""` : évite les questions interactives (nom complet, téléphone...) qui n'ont pas de sens pour un compte de service.

Vérification :

```bash
id backupsync
ls -ld /home/backupsync
```

Résultat (sur Ubuntu-DC) :

```
uid=1001(backupsync) gid=1001(backupsync) groups=1001(backupsync),100(users)
drwxr-x--- 2 backupsync backupsync 4096 Dec  2 14:30 /home/backupsync/
```

Même opération faite à l'identique sur Ubuntu-01.

## Préparation du dossier `.ssh`

Sur chaque machine :

```bash
sudo mkdir /home/backupsync/.ssh
sudo chown backupsync:backupsync /home/backupsync/.ssh
sudo chmod 700 /home/backupsync/.ssh
```

- `chown backupsync:backupsync` : le dossier doit appartenir à `backupsync`, pas à `root` qui l'a créé via `sudo`.
- `chmod 700` : ni le groupe ni les autres utilisateurs n'ont le moindre droit sur ce dossier, seul `backupsync` peut y accéder. C'est une règle stricte de SSH : si `.ssh` est accessible par d'autres utilisateurs, même en lecture seule, SSH refuse purement et simplement de l'utiliser.

Vérification :

```bash
sudo ls -lad /home/backupsync/.ssh
drwx------ 2 backupsync backupsync 4096 Dec  2 14:34 /home/backupsync/.ssh
```

Une tentative de `ls` sans `sudo` (en tant qu'utilisateur `admincyber` ou `admin01`) renvoie "Permission refusée" — comportement normal et attendu, confirmant que les permissions `700` fonctionnent bien.

Même résultat obtenu de façon symétrique sur les deux machines.
