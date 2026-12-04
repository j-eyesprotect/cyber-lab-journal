[08-test-restauration-reel.md](https://github.com/user-attachments/files/35873034/08-test-restauration-reel.md)
# Phase D - Test de restauration réelle

## Contexte
Avoir des sauvegardes ne vaut rien tant qu'on n'a pas prouvé qu'on sait les restaurer. Ce test simule un incident réel (suppression accidentelle d'un dossier entier, par erreur humaine) et vérifie qu'on est capable de remettre les données en place à partir des sauvegardes existantes.

## Scénario simulé
Perte totale du dossier `administration` sur Ubuntu-DC, comme si un stagiaire avait fait un `rm -rf` qu'il n'aurait pas dû faire. Aucune donnée réellement sensible dans ce dossier (fichiers texte de simulation), donc test sans risque pour le labo.

## Étape 0 — Capturer l'état "avant" (avant toute suppression)

Règle de base avant un test destructif : toujours noter l'état existant, pour savoir exactement quoi recréer après plutôt que de deviner.

```bash
sudo ls -la /srv/entreprise/administration
ls -ld /srv/entreprise/administration
getent group 2001113
```

Résultat :
```
drwxrws--- 2 root 2001113 4096 Dec  4 13:10 .
-rw-r--r--  1 root     2001113    0 Nov  4 10:10 note_interne.txt
-rwxrw----+ 1 1002     2001113  110 Dec  1 10:25 note_interne2.txt
-rwxrw----+ 1 slaurent 2001113   80 Dec  4 06:54 note_interne3.txt

gg_administration:x:2001113:
```

- Dossier : propriétaire `root`, groupe `gg_administration` (GID `2001113`), mode `2750` (SGID actif, le `s` à la place du `x` du groupe).
- `note_interne2.txt` et `note_interne3.txt` ont des **ACL étendues** (le `+` après les permissions) et des propriétaires individuels (`1002`, `slaurent`) — point à surveiller après restauration.

## Étape 1 — Simuler l'incident

```bash
sudo rm -rf /srv/entreprise/administration
```

## Étape 2 — Recréer le dossier avec les bonnes permissions

```bash
sudo mkdir /srv/entreprise/administration
sudo chgrp gg_administration /srv/entreprise/administration
sudo chmod 2770 /srv/entreprise/administration
```

(`2770` plutôt que `2750` : ajusté pour rester cohérent avec les autres dossiers de départements du labo, qui utilisent ce mode.)

Vérification :
```
drwxrws--- 2 root gg_administration 4096 Dec  4 13:16 /srv/entreprise/administration
```

## Étape 3 — Identifier la dernière sauvegarde disponible

```bash
sudo ls -1t /var/backups/entreprise/administration | grep -E '^[0-9]{4}-' | head -n 1
```
→ `2026-12-04_13-00-01`

(`ls -1t` trie du plus récent au plus ancien, `head -n 1` prend le premier de la liste — logique inverse de la rotation des scripts de sauvegarde, qui utilise `tail -n +6` sur le même tri pour prendre les plus anciens.)

## Étape 4 — Restaurer le contenu

```bash
sudo cp -r /var/backups/entreprise/administration/2026-12-04_13-00-01/. /srv/entreprise/administration/
```

## Étape 5 — Vérifier

```bash
sudo ls -la /srv/entreprise/administration/
```

Résultat :
```
drwxrws--- 2 root gg_administration 4096 Dec  4 13:20 .
-rw-r--r-- 1 root gg_administration    0 Dec  4 13:20 note_interne.txt
-rwxr----- 1 root gg_administration  110 Dec  4 13:20 note_interne2.txt
-rwxr----- 1 root gg_administration   80 Dec  4 13:20 note_interne3.txt
```

## Analyse du résultat

**✅ Le SGID a fonctionné correctement.** Les 3 fichiers restaurés appartiennent tous au groupe `gg_administration`, alors que c'est `root` qui a fait la copie — sans le SGID sur le dossier parent, ils auraient hérité du groupe principal de root. La preuve que l'héritage automatique de groupe fonctionne comme prévu, y compris après une restauration.

**⚠️ Pertes constatées, et pourquoi** : le script de sauvegarde utilise `cp -r` tout simple, sans l'option `-p`/`--preserve`. Conséquences, visibles dès la sauvegarde initiale (pas seulement à la restauration) :
- **Propriétaire perdu** : tous les fichiers restaurés appartiennent à `root`, plus à `1002` ou `slaurent` comme à l'origine.
- **ACL perdues** : le `+` après les permissions de `note_interne2.txt`/`note_interne3.txt` a disparu.
- **Mode légèrement différent** : `rwxrw----` est devenu `rwxr-----` (perte du droit d'écriture groupe, conséquence indirecte de la perte de l'ACL/du mode exact).

Ces pertes ont eu lieu dès la première copie (`/srv` → `/var/backups`), la restauration n'a fait que reproduire fidèlement ce qui restait dans la sauvegarde — déjà dégradée à ce moment-là. Limite connue de cette méthode de sauvegarde, à garder en tête : fiable pour le contenu et la structure, pas pour les métadonnées fines (propriétaire, ACL).

**⚠️ Fenêtre de perte de données** : toute donnée créée ou modifiée dans `administration` après la dernière sauvegarde (ici 13h00) aurait été perdue définitivement par cet incident — limite inhérente à toute sauvegarde périodique (par opposition à une réplication en temps réel). Pas démontré concrètement dans ce test (aucun changement n'a eu lieu entre la dernière sauvegarde et la suppression), mais un point essentiel à avoir en tête et à pouvoir expliquer.

## Bilan
Test de restauration réussi : structure, contenu et permissions de groupe (via SGID) correctement rétablis à partir d'une sauvegarde existante. Limites identifiées et comprises (perte de propriétaire/ACL, fenêtre de perte de données entre deux sauvegardes) plutôt que découvertes en situation réelle de crise — c'était justement l'objectif de ce test.

Phase D validée.
