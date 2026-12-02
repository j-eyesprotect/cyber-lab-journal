[03-sécurisation-avec-rsync.md](https://github.com/user-attachments/files/35754320/03-securisation-avec-rsync.md)

# Phase C - Sécurisation des clés avec rrsync

## Contexte

Les deux sens de connexion SSH (DC ↔ 01) fonctionnent déjà par authentification par clé, sans mot de passe (voir `02-Clés-ssh-connexion.md`). Mais en l'état, chaque clé permet d'ouvrir un shell complet sur la machine distante avec les droits de `backupsync`. Si une clé privée fuit, l'attaquant peut faire ce qu'il veut avec ce compte.

Objectif de cette étape : restreindre chaque clé pour qu'elle ne puisse **que** déposer des fichiers de sauvegarde dans un dossier précis, et rien d'autre (pas de shell, pas de lecture, pas d'accès à d'autres dossiers).

## Vérification de `rrsync`

`rrsync` (restricted rsync) est un script livré avec le paquet `rsync`, conçu exactement pour ça : forcer une connexion SSH à n'exécuter que des opérations `rsync`, limitées à un seul dossier.

```bash
dpkg -L rsync | grep rrsync
```

Résultat sur les deux machines :
```
/usr/bin/rrsync
/usr/share/man/man1/rrsync.1.gz
```

Déjà installé et exécutable, rien à préparer.

## Création des dossiers de réception

Chaque machine a besoin d'un dossier dédié pour recevoir les fichiers envoyés par l'autre :

Sur Ubuntu-01 :
```bash
sudo mkdir -p /var/backups/received-from-dc
sudo chown backupsync:backupsync /var/backups/received-from-dc
sudo chmod 700 /var/backups/received-from-dc
```

Sur Ubuntu-DC (en miroir) :
```bash
sudo mkdir -p /var/backups/received-from-01
sudo chown backupsync:backupsync /var/backups/received-from-01
sudo chmod 700 /var/backups/received-from-01
```

## Restriction des clés dans `authorized_keys`

Sur chaque machine, la ligne de clé publique de l'autre machine est modifiée pour ajouter des options **avant** la clé elle-même :

Sur Ubuntu-01 (restreint la clé de DC) :
```
command="/usr/bin/rrsync -wo /var/backups/received-from-dc",no-pty,no-port-forwarding,no-X11-forwarding,no-agent-forwarding ssh-ed25519 AAAA... root@ubuntu-dc
```

Sur Ubuntu-DC (restreint la clé de 01) :
```
command="/usr/bin/rrsync -wo /var/backups/received-from-01",no-pty,no-port-forwarding,no-X11-forwarding,no-agent-forwarding ssh-ed25519 AAAA... root@ubuntu-01
```

Explication :
- `command="/usr/bin/rrsync -wo <dossier>"` : quoi que le client SSH essaie de faire, le serveur exécute uniquement cette commande. `rrsync` restreint strictement l'accès au dossier donné. `-wo` (write only) : cette clé peut uniquement déposer des fichiers, jamais en lire ou en extraire.
- `no-pty` : interdit l'ouverture d'un terminal interactif.
- `no-port-forwarding`, `no-X11-forwarding`, `no-agent-forwarding` : désactivent d'autres fonctionnalités SSH annexes inutiles ici, qui pourraient être détournées si la clé fuitait.

**Piège rencontré** : un espace en trop entre le guillemet fermant de `command="..."` et la virgule suivante (`"..." ,no-pty`) a cassé le format. Dans `authorized_keys`, les options doivent former une seule liste **sans espace** entre elles (seul l'intérieur des guillemets de `command=` peut contenir des espaces). Un espace en dehors des guillemets fait croire à SSH que la liste d'options est terminée, et la ligne devient invalide. Correction : suppression de l'espace en trop.

## Résolution de noms (`/etc/hosts`)

Pour éviter de manipuler des adresses IP brutes dans les commandes et futurs scripts, une entrée a été ajoutée dans `/etc/hosts` sur chaque machine :

Sur Ubuntu-DC :
```
192.168.10.20 ubuntu-01
```

Sur Ubuntu-01 :
```
192.168.10.10 ubuntu-dc
```

Vérifié avec `ping -c 2 ubuntu-01` (depuis DC) et `ping -c 2 ubuntu-dc` (depuis 01) : résolution fonctionnelle dans les deux sens.

## Test de la connexion restreinte

Avec la commande forcée en place, un simple `ssh backupsync@...` n'ouvre plus de shell. Le test se fait avec une vraie commande `rsync` :

```bash
echo "ceci est un test" | sudo tee /tmp/test-rsync.txt
sudo rsync -av -e "ssh -i /root/.ssh/backupsync_to_01" /tmp/test-rsync.txt backupsync@ubuntu-01:/var/backups/received-from-dc/
```

**Piège rencontré** : cette commande a échoué avec l'erreur :
```
rsync: [Receiver] mkdir "/var/backups/received-from-dc/var/backups/received-from-dc" failed: No such file or directory (2)
```

En cause : `rrsync` impose déjà le dossier `/var/backups/received-from-dc` côté serveur. En redonnant ce même chemin absolu côté client, `rsync` concatène les deux, créant un chemin en double imbriqué — le même type de piège que le "cp -r source dest" vu au niveau 2 des phases A/B.

**Correction** : ne rien mettre comme chemin après les deux-points côté client, puisque le dossier de destination est déjà imposé par `rrsync` :

```bash
sudo rsync -av -e "ssh -i /root/.ssh/backupsync_to_01" /tmp/test-rsync.txt backupsync@ubuntu-01:
```

## Résultat

Testé dans les deux sens avec succès :
- DC → 01 : fichier reçu dans `/var/backups/received-from-dc/`
- 01 → DC : fichier reçu dans `/var/backups/received-from-01/`

Les clés sont maintenant restreintes à une seule action (dépôt de fichiers par rsync), dans un seul dossier, sans accès shell. Même en cas de fuite d'une clé privée, l'impact est limité à un dépôt de fichiers dans ce dossier précis.

**Étape suivante** : automatiser ce transfert via un script branché sur le cron existant, pour qu'il envoie réellement le contenu des sauvegardes locales vers l'autre machine (voir `04-script-transfert-auto-et-cronjob.md`).
