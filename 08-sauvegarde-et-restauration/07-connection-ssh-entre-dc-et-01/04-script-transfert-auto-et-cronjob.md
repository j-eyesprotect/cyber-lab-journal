[04-script-transfert-auto-et-cronjob.md](https://github.com/user-attachments/files/35834567/04-script-transfert-auto-et-cronjob.md)
# Phase C - Script de transfert automatisé des sauvegardes (DC → 01)

## Contexte
Les connexions SSH restreintes via `rrsync` sont en place et testées dans les deux sens (voir 03-sécurisation-avec-rsync.md). Il reste à automatiser le transfert réel des sauvegardes de chaque département (commerciaux, administration, direction, informatique) depuis Ubuntu-DC vers Ubuntu-01.

## Objectif
- Envoyer uniquement ce qui est nouveau (pas retransférer ce qui a déjà été envoyé).
- Ne pas planter si Ubuntu-01 est injoignable (juste logguer et continuer).
- Rester dans le contexte d'exécution habituel : le script tourne via le cron de **root** sur Ubuntu-DC (comme les scripts de sauvegarde existants), et utilise la clé privée `/root/.ssh/backupsync_to_01` pour se connecter *en tant que* `backupsync` côté distant.

## Première version : un seul département (commerciaux)

```bash
#!/bin/bash
echo "===== Tranfert de sauvegarde automatisé par backupsync ====="

DERNIER=$(ls -1 /var/backups/entreprise/commerciaux | grep -E '^[0-9]{4}-' | tail -n 1)
MARKER=/var/backups/entreprise/commerciaux/.last_sent
SRC=/var/backups/entreprise/commerciaux/$DERNIER

if [ ! -f "$MARKER" ] || [ "$SRC" -nt "$MARKER" ]; then
    echo "Nouveau backup détecté : $DERNIER"
    if rsync -av -e "ssh -i /root/.ssh/backupsync_to_01" /var/backups/entreprise/commerciaux/ backupsync@ubuntu-01:commerciaux/; then
        touch "$MARKER"
        echo "Transfert réussi"
    else
        echo "Connexion à ubuntu-01 impossible, transfert ignoré"
    fi
else
    echo "Aucun nouveau backup à transférer"
fi
```

### Principe
- `DERNIER` : nom du dossier daté le plus récent dans `commerciaux` (le `grep` filtre les fichiers parasites comme `note_interne.txt` qui traînent à côté des dossiers datés).
- `MARKER` (`.last_sent`) : trace du dernier envoi réussi, distinct du `.last_backup` du script de sauvegarde (qui sert à un autre usage).
- La comparaison `[ "$SRC" -nt "$MARKER" ]` ("newer than") détermine s'il y a un backup plus récent que le dernier envoi.
- Le `touch "$MARKER"` n'a lieu **que si** le `rsync` a réussi, pour que le script réessaie au prochain passage en cas d'échec.

### Problèmes rencontrés et corrections

**1. Erreur `mkdir ... failed: No such file or directory`**
Premier essai : la commande ciblait directement `backupsync@ubuntu-01:commerciaux/$DERNIER/`. Côté distant, ni `commerciaux/` ni le sous-dossier daté n'existaient encore — `rsync` ne crée qu'**un seul niveau** de dossier manquant par `mkdir()`, pas deux d'un coup. Avec deux niveaux absents simultanément, ça échoue.
**Correction** : transférer tout le contenu du dossier `commerciaux/` (source **et** destination s'arrêtent à `commerciaux/`, sans le sous-dossier daté après). Le premier passage ne crée alors qu'un seul niveau nouveau (`commerciaux/`), ce qui fonctionne. `rsync` ne retransfère ensuite que les dossiers datés réellement nouveaux ou modifiés (il est incrémental par nature).

**2. `touch` exécuté même en cas d'échec**
Une version intermédiaire appelait `rsync` sans l'entourer d'un `if ... then / else`, donc `touch "$MARKER"` s'exécutait juste après, que le transfert ait réussi ou non.
**Correction** : englober l'appel `rsync` dans un `if rsync ...; then ... else ... fi`, pour que le marqueur ne soit mis à jour qu'en cas de succès réel.

**3. Marqueur pollué par un essai raté**
Conséquence du bug n°2 : un essai ayant échoué avait quand même créé `.last_sent`, ce qui a fait croire au script, par la suite, qu'il n'y avait "aucun nouveau backup à transférer" alors que le dernier backup n'avait jamais été réellement envoyé.
**Correction ponctuelle** : suppression manuelle du fichier `.last_sent` erroné (`sudo rm .../commerciaux/.last_sent`) pour réinitialiser la détection.

### Résultat du test
```
Nouveau backup détecté : 2026-12-03_11-00-01
sending incremental file list
created directory commerciaux
[... 4 dossiers datés + .last_backup transférés ...]
sent 5.294 bytes  received 761 bytes
Transfert réussi
```
Vérifié côté Ubuntu-01 : `commerciaux/` créé dans `received-from-dc/`, avec les 4 backups datés dedans.

## Généralisation : boucle sur les 4 départements

Une fois le principe validé sur un seul département, le même bloc est répété pour `administration`, `direction` et `informatique` via une boucle `for`, pour éviter de dupliquer le code 4 fois :

```bash
#!/bin/bash
echo "===== Tranfert de sauvegarde automatisé par backupsync ====="

for DEPT in commerciaux administration direction informatique; do
    DERNIER=$(ls -1 /var/backups/entreprise/$DEPT | grep -E '^[0-9]{4}-' | tail -n 1)
    MARKER=/var/backups/entreprise/$DEPT/.last_sent
    SRC=/var/backups/entreprise/$DEPT/$DERNIER

    if [ ! -f "$MARKER" ] || [ "$SRC" -nt "$MARKER" ]; then
        echo "[$DEPT] Nouveau backup détecté : $DERNIER"
        if rsync -av -e "ssh -i /root/.ssh/backupsync_to_01" /var/backups/entreprise/$DEPT/ backupsync@ubuntu-01:$DEPT/; then
            touch "$MARKER"
            echo "[$DEPT] Transfert réussi"
        else
            echo "[$DEPT] Connexion à ubuntu-01 impossible, transfert ignoré"
        fi
    else
        echo "[$DEPT] Aucun nouveau backup à transférer"
    fi
done
```

`$DEPT` prend tour à tour chaque nom de la liste ; tout le bloc entre `do` et `done` s'exécute une fois par département. Le préfixe `[$DEPT]` dans chaque message permet de savoir précisément lequel a réussi, échoué, ou n'avait rien de nouveau.

Testé et fonctionnel sur Ubuntu-DC pour les 4 départements.

## Script de nettoyage côté réception (Ubuntu-01)

La clé SSH restreinte (`rrsync -wo`) ne permet aucune commande à distance (pas de shell, `no-pty`) — impossible donc de faire le ménage dans `received-from-dc/` depuis Ubuntu-DC. Il faut un script de rotation **local**, exécuté sur Ubuntu-01 elle-même, en root, sans SSH ni rsync (tout est déjà sur la même machine).

Même logique de rotation que les scripts de sauvegarde existants (garder les 5 plus récents), combinée à la boucle `for` sur les départements :

```bash
#!/bin/bash
echo "===== nettoyage dossiers backup receive from DC ====="

for DEPT in commerciaux administration direction informatique; do

    COUNT=$(ls -1t /var/backups/received-from-dc/$DEPT/ | wc -l)
    if [ "$COUNT" -gt 5 ]; then
        ls -1t /var/backups/received-from-dc/$DEPT/ | tail -n +6 | while read -r ancien; do
            rm -rf /var/backups/received-from-dc/$DEPT/$ancien
            echo "[$DEPT]=== dossier nettoyé ==="
        done
    else
        echo "[$DEPT]=== rien à supprimer ==="
    fi
done
```

### Erreur de structure rencontrée et correction
Une version intermédiaire remplaçait le `done` fermant le `while` par un `else` destiné à l'`if` englobant — syntaxiquement invalide, car `if/then/else/fi` et `while/do/done` sont deux structures indépendantes, chacune avec son propre mot de fermeture. Le `while` imbriqué dans l'`if` doit être fermé (`done`) **avant** d'écrire le `else` de l'`if`.

Testé et fonctionnel sur Ubuntu-01 (sortie "rien à supprimer" cohérente, chaque département ayant ≤ 5 backups reçus au moment du test — la branche de suppression n'a pas encore été testée en conditions réelles, faute de dépasser le seuil).

## Cronjobs

Les sauvegardes locales tournent déjà à `0 * * * *` sur DC et sur 01. Les deux nouvelles étapes s'enchaînent avec un décalage, pour laisser le temps à chaque étape précédente de finir :

| Étape | Machine | Horaire | Pourquoi ce décalage |
|---|---|---|---|
| Sauvegarde locale | DC + 01 | `0 * * * *` | déjà en place |
| Transfert DC → 01 | DC | `5 * * * *` | 5 min après la sauvegarde locale de DC |
| Nettoyage des reçus | Ubuntu-01 | `10 * * * *` | 5 min de plus pour être sûr que le transfert est arrivé |

Sur Ubuntu-DC (`sudo crontab -e`) :
```
5 * * * * /usr/local/bin/transfert-vers-01.sh
```

Sur Ubuntu-01 (`sudo crontab -e`) :
```
10 * * * * /usr/local/bin/clean-backups-receivre-from-dc.sh
```

Activés le 2026-12-03 vers 20h55. À vérifier le lendemain : logs/comportement du passage de 21h00 (heure locale Paris) / 20h00 UTC (heure des serveurs Linux).

## Prochaine étape (à faire la prochaine session)
- Script symétrique de transfert **01 → DC** (même principe, juste la direction inversée).
- Script de nettoyage côté DC pour `received-from-01/` (même logique que celui d'Ubuntu-01 ci-dessus).
- Cronjobs associés pour ces deux scripts.
- Vérifier le bon déroulement de l'enchaînement complet (sauvegarde → transfert → nettoyage) sur un ou plusieurs cycles horaires avant de considérer la Phase C terminée.
