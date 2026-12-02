# Phase C - Création des clés SSH et test des connexions

## Principe

L'échange étant bidirectionnel (DC → 01 et 01 → DC), il faut **deux paires de clés distinctes**, une par sens :

- Une clé générée sur Ubuntu-DC, utilisée par `root` (propriétaire du cronjob) pour se connecter à Ubuntu-01 en tant que `backupsync`.
- Une clé générée sur Ubuntu-01, utilisée par `root` pour se connecter à Ubuntu-DC en tant que `backupsync`.

Une clé SSH va toujours par paire : une clé **privée**, qui ne doit jamais quitter la machine qui l'a générée, et une clé **publique**, qui est copiée sur la machine distante pour autoriser l'accès.

La clé n'a volontairement **pas de passphrase** : le script qui l'utilisera tourne via cron, sans personne pour taper un mot de passe.

## Génération de la clé DC → 01 (sur Ubuntu-DC)

```bash
sudo ssh-keygen -t ed25519 -f /root/.ssh/backupsync_to_01 -N ""
```

- `-t ed25519` : type de clé moderne, recommandé (plus rapide et plus sûr que l'ancien RSA).
- `-f /root/.ssh/backupsync_to_01` : nom explicite du fichier, pour bien identifier à quoi sert cette clé.
- `-N ""` : passphrase vide (authentification automatisée, sans intervention humaine).

Deux fichiers créés : `backupsync_to_01` (clé privée) et `backupsync_to_01.pub` (clé publique).

## Génération de la clé 01 → DC (sur Ubuntu-01)

Même commande, nom adapté au sens inverse :

```bash
sudo ssh-keygen -t ed25519 -f /root/.ssh/backupsync_to_dc -N ""
```

## Dépôt des clés publiques

Sur la machine de **destination**, on colle la clé publique de l'autre machine dans `authorized_keys` du compte `backupsync` :

```bash
sudo nano /home/backupsync/.ssh/authorized_keys
```

(coller la ligne de clé publique correspondante, une seule ligne)

```bash
sudo chown backupsync:backupsync /home/backupsync/.ssh/authorized_keys
sudo chmod 600 /home/backupsync/.ssh/authorized_keys
```

- La clé publique de DC (`backupsync_to_01.pub`) est déposée dans `authorized_keys` **sur Ubuntu-01**.
- La clé publique de 01 (`backupsync_to_dc.pub`) est déposée dans `authorized_keys` **sur Ubuntu-DC**.
- `chmod 600` : seul le propriétaire (`backupsync`) peut lire/écrire ce fichier — même règle stricte que pour le dossier `.ssh`, sinon SSH refuse de l'utiliser.

## Test de connexion DC → 01

Depuis Ubuntu-DC :

```bash
sudo ssh -i /root/.ssh/backupsync_to_01 backupsync@192.168.10.20
```

Connexion réussie, sans mot de passe demandé.

**Remarque** : une première tentative avec le nom d'hôte (`backupsync@ubuntu-01`) a échoué car le nom n'est pas résolu depuis Ubuntu-DC (pas d'entrée dans `/etc/hosts` ni de zone DNS correspondante) — un problème de résolution de nom, pas un problème SSH. Contournement : utilisation directe de l'adresse IP. Correctif possible pour plus tard : ajouter une entrée dans `/etc/hosts`.

## Test de connexion 01 → DC

Depuis Ubuntu-01 :

```bash
sudo ssh -i /root/.ssh/backupsync_to_dc backupsync@192.168.10.10
```

**Erreur rencontrée au premier essai** : utilisation par erreur du nom de clé `backupsync_to_01` (qui n'existe que sur Ubuntu-DC) au lieu de `backupsync_to_dc` (la clé générée localement sur Ubuntu-01). Le message `Identity file ... not accessible: No such file or directory` a fait retomber SSH sur une demande de mot de passe. Correction : utilisation du bon nom de fichier (`backupsync_to_dc`), connexion réussie sans mot de passe.

## Bilan

Les deux sens de connexion fonctionnent par authentification par clé, sans mot de passe :
- `backupsync_to_01` (sur DC) → connexion vers `backupsync@01`
- `backupsync_to_dc` (sur 01) → connexion vers `backupsync@DC`

**Étape de sécurisation prévue ensuite (pas encore faite à ce stade)** : restreindre chaque clé via une commande forcée (`command="..."` dans `authorized_keys`, via le script `rrsync` fourni avec le paquet `rsync`), pour que la clé ne puisse exécuter qu'une synchronisation rsync dans un dossier précis, et jamais ouvrir un shell complet — même en cas de fuite de la clé privée.
