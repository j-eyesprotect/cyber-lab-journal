[04-script-transfert-auto-et-cronjob.md](https://github.com/user-attachments/files/35859437/04-script-transfert-auto-et-cronjob.md)
# Phase C - Script de transfert automatisé des sauvegardes (DC ↔ 01)

## Contexte
Les connexions SSH restreintes via `rrsync` sont en place et testées dans les deux sens (voir 03-sécurisation-avec-rsync.md). Il reste à automatiser le transfert réel des sauvegardes depuis Ubuntu-DC vers Ubuntu-01 (4 départements), puis dans l'autre sens, depuis Ubuntu-01 vers Ubuntu-DC (logs centralisés, source unique).

## Objectif
- Envoyer uniquement ce qui est nouveau (pas retransférer ce qui a déjà été envoyé).
- Ne pas planter si la machine distante est injoignable (juste logguer et continuer).
- Rester dans le contexte d'exécution habituel : chaque script tourne via le cron de **root** sur sa machine (comme les scripts de sauvegarde existants), et utilise sa clé privée dédiée pour se connecter *en tant que* `backupsync` côté distant.

---

# Sens DC → 01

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

Testé et fonctionnel sur Ubuntu-DC pour les 4 départements. Fichier : `/usr/local/bin/transfert-vers-01.sh`.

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

Testé et fonctionnel sur Ubuntu-01 (sortie "rien à supprimer" cohérente, chaque département ayant ≤ 5 backups reçus au moment du test — la branche de suppression n'a pas encore été testée en conditions réelles, faute de dépasser le seuil). Fichier : `/usr/local/bin/clean-backups-receivre-from-dc.sh`.

---

# Sens 01 → DC

Même principe que DC → 01, mais plus simple : Ubuntu-01 n'a qu'**une seule source** à transférer (`/var/backups/logs-remote/`, les logs centralisés — voir 06-sauvegarde-logs-ubuntu-01.md), contrairement aux 4 départements de DC. Pas besoin de boucle `for`.

⚠️ Point de vigilance rencontré : ne pas confondre `/var/log/remote/` (la source **brute**, utilisée par `save-logs-auto.sh` pour faire la sauvegarde initiale) avec `/var/backups/logs-remote/` (le dossier de **sauvegardes déjà faites**, celui qu'il faut transférer vers DC). Exactement la même distinction que `/srv/entreprise/...` (source brute) vs `/var/backups/entreprise/...` (sauvegardes) côté DC.

## Script de transfert (Ubuntu-01 → Ubuntu-DC)

Repris directement de la version "un seul département" ci-dessus, adapté à la source unique :

```bash
#!/bin/bash
echo "===== Transfert de sauvegarde automatisé vers Ubuntu-DC ====="

DERNIER=$(ls -1 /var/backups/logs-remote | grep -E '^[0-9]{4}-' | tail -n 1)
MARKER=/var/backups/logs-remote/.last_sent
SRC=/var/backups/logs-remote/$DERNIER

if [ ! -f "$MARKER" ] || [ "$SRC" -nt "$MARKER" ]; then
    echo "Nouveau backup détecté : $DERNIER"
    if rsync -av -e "ssh -i /root/.ssh/backupsync_to_dc" /var/backups/logs-remote/ backupsync@ubuntu-dc:logs-remote/; then
        touch "$MARKER"
        echo "Transfert réussi"
    else
        echo "Connexion à ubuntu-dc impossible, transfert ignoré"
    fi
else
    echo "Aucun nouveau backup à transférer"
fi
```

Différences avec la version `commerciaux` : source (`/var/backups/logs-remote`), clé (`backupsync_to_dc`, générée *sur* Ubuntu-01 pour se connecter *vers* DC), destination (`backupsync@ubuntu-dc`), pas de boucle. Fichier : `/usr/local/bin/save-backups-logs-remote.sh`.

## Script de nettoyage côté réception (Ubuntu-DC)

Même logique que le nettoyage sur Ubuntu-01, mais sans boucle puisqu'il n'y a qu'une seule source reçue (`received-from-01/logs-remote/` n'existe pas en sous-dossier par département — tout est dans `received-from-01/` directement) :

```bash
#!/bin/bash
echo "===== nettoyage dossiers backup receive from 01 ====="

COUNT=$(ls -1t /var/backups/received-from-01/ | wc -l)
if [ "$COUNT" -gt 5 ]; then
    ls -1t /var/backups/received-from-01/ | tail -n +6 | while read -r ancien; do
        rm -rf /var/backups/received-from-01/$ancien
        echo "=== dossier nettoyé : $ancien ==="
    done
else
    echo "=== rien à supprimer ==="
fi
```

Écrit en autonomie, correct du premier coup après une relecture attentive (seul point à surveiller en général sur ce genre de script recyclé : bien remplacer **tous** les chemins et variables de l'ancienne version, pas seulement une partie). Fichier : `/usr/local/bin/clean-backups-received-from-01.sh`.

---

## Cronjobs (les deux sens)

Les sauvegardes locales tournent déjà à `0 * * * *` sur DC et sur 01. Chaque sens (transfert puis nettoyage) s'enchaîne avec un décalage, pour laisser le temps à l'étape précédente de finir :

| Étape | Machine | Horaire | Pourquoi ce décalage |
|---|---|---|---|
| Sauvegarde locale | DC + 01 | `0 * * * *` | déjà en place |
| Transfert DC → 01 | DC | `5 * * * *` | 5 min après la sauvegarde locale de DC |
| Nettoyage des reçus (depuis DC) | Ubuntu-01 | `10 * * * *` | 5 min de plus pour être sûr que le transfert est arrivé |
| Transfert 01 → DC | Ubuntu-01 | `5 * * * *` | 5 min après la sauvegarde locale de 01 |
| Nettoyage des reçus (depuis 01) | Ubuntu-DC | `10 * * * *` | 5 min de plus pour être sûr que le transfert est arrivé |

Sur Ubuntu-DC (`sudo crontab -e`) :
```
0 * * * * /usr/local/bin/save-backups-entreprise.sh
5 * * * * /usr/local/bin/transfert-vers-01.sh
10 * * * * /usr/local/bin/clean-backups-received-from-01.sh
```

Sur Ubuntu-01 (`sudo crontab -e`) :
```
0 * * * * /usr/local/bin/save-logs-auto.sh
5 * * * * /usr/local/bin/save-backups-logs-remote.sh
10 * * * * /usr/local/bin/clean-backups-receivre-from-dc.sh
```

Activés le 2026-12-03 (sens DC→01, vers 20h55) et le 2026-12-04 (sens 01→DC, vers 08h40).

## Redirection de sortie des cronjobs vers des logs

Comme noté plus haut, cron ne conserve pas les `echo` des scripts par défaut (pas de terminal pour les afficher). Ajout d'une redirection de sortie sur chaque ligne de cron, pour garder un historique consultable à tout moment sans avoir à être présent au moment de l'exécution.

Sur Ubuntu-DC (`sudo crontab -e`) :
```
0 * * * * /usr/local/bin/save-backups-entreprise.sh >> /var/log/save-backups-entreprise.log 2>&1
5 * * * * /usr/local/bin/transfert-vers-01.sh >> /var/log/transfert-vers-01.log 2>&1
10 * * * * /usr/local/bin/clean-backups-received-from-01.sh >> /var/log/clean-backups-received-from-01.log 2>&1
```

Sur Ubuntu-01 (`sudo crontab -e`) :
```
0 * * * * /usr/local/bin/save-logs-auto.sh >> /var/log/save-logs-auto.log 2>&1
5 * * * * /usr/local/bin/save-backups-logs-remote.sh >> /var/log/save-backups-logs-remote.log 2>&1
10 * * * * /usr/local/bin/clean-backups-receivre-from-dc.sh >> /var/log/clean-backups-receivre-from-dc.log 2>&1
```

- `>> fichier.log` : ajoute la sortie normale à la suite du fichier (sans écraser l'historique des passages précédents).
- `2>&1` : redirige aussi les messages d'erreur dans le même fichier.

Consultation à tout moment, sans attendre d'être devant l'écran à l'heure d'exécution :
```bash
cat /var/log/transfert-vers-01.log
# ou, pour ne voir que les derniers passages si le fichier s'allonge :
tail -n 20 /var/log/transfert-vers-01.log
```

### Horodatage des passages dans les logs

Les fichiers de log ne contenaient au départ aucune heure — juste les `echo` du script, sans savoir quand chaque bloc avait eu lieu. Ajout de la date/heure directement sur le premier `echo` de chaque script (celui qui annonce son nom), pour que chaque passage dans le log commence par un horodatage :

```bash
echo "===== $(date '+%F %T') - nettoyage dossiers backup receive from DC ====="
```

`$(date '+%F %T')` : `%F` → date au format `AAAA-MM-JJ`, `%T` → heure `HH:MM:SS`. Même ajout fait sur le premier `echo` des 6 scripts (sauvegarde, transfert, nettoyage, dans les deux sens).

## Script annexe : simulation d'activité pour tester le pipeline

Pour éviter d'avoir à générer manuellement du changement depuis Win-Client (connexion à chaque compte, etc.), un script de simulation tourne sur Ubuntu-DC : à chaque passage, il choisit un département au hasard parmi les 4 et une action au hasard (créer, modifier ou supprimer un fichier texte), directement dans `/srv/entreprise/$DEPT/` — la source brute utilisée par le script de sauvegarde (`save-backups-entreprise.sh`).

Tourne en root via cron, donc pas de souci de permissions pour écrire dans les dossiers protégés par groupe (le bit SGID fait hériter automatiquement le bon groupe aux nouveaux fichiers). Pour ne jamais toucher aux vrais fichiers du labo (`note_interne.txt`, etc.), le script ne crée, modifie et supprime que des fichiers qu'il a lui-même générés, préfixés `sim_`.

```bash
#!/bin/bash
echo "===== $(date '+%F %T') - simulation d'activité entreprise ====="

DEPARTEMENTS=(commerciaux administration direction informatique)
DEPT=${DEPARTEMENTS[$RANDOM % 4]}
DOSSIER=/srv/entreprise/$DEPT

ACTIONS=(creer modifier supprimer)
ACTION=${ACTIONS[$RANDOM % 3]}

case "$ACTION" in
    creer)
        FICHIER="$DOSSIER/sim_$(date +%s).txt"
        echo "Fichier généré automatiquement le $(date '+%F %T')" > "$FICHIER"
        chgrp --reference="$DOSSIER" "$FICHIER"
        echo "[$DEPT] Création : $(basename "$FICHIER")"
        ;;
    modifier)
        CIBLE=$(ls -1 "$DOSSIER" | grep '^sim_' | shuf -n 1)
        if [ -n "$CIBLE" ]; then
            echo "Ligne ajoutée le $(date '+%F %T')" >> "$DOSSIER/$CIBLE"
            echo "[$DEPT] Modification : $CIBLE"
        else
            echo "[$DEPT] Aucun fichier simulé à modifier pour l'instant"
        fi
        ;;
    supprimer)
        CIBLE=$(ls -1 "$DOSSIER" | grep '^sim_' | shuf -n 1)
        if [ -n "$CIBLE" ]; then
            rm -f "$DOSSIER/$CIBLE"
            echo "[$DEPT] Suppression : $CIBLE"
        else
            echo "[$DEPT] Aucun fichier simulé à supprimer pour l'instant"
        fi
        ;;
esac
```

- `$RANDOM % 4` / `$RANDOM % 3` : bash génère un nombre aléatoire, le modulo le ramène dans la plage voulue pour choisir un index au hasard dans chaque liste.
- `shuf -n 1` : prend une ligne au hasard dans une liste de noms de fichiers, pour cibler un fichier `sim_` aléatoire à modifier ou supprimer.
- Si aucun fichier `sim_` n'existe encore dans le département tiré (cas du tout début), les actions modifier/supprimer ne plantent pas, elles l'indiquent juste dans le log et ne font rien.

Fichier : `/usr/local/bin/simulation-activite.sh`, `root:root`, `chmod 750`.

Cron (toutes les 5 minutes, loggé) :
```
*/5 * * * * /usr/local/bin/simulation-activite.sh >> /var/log/simulation-activite.log 2>&1
```

Objectif : générer de l'activité réaliste dans les 4 départements sans intervention manuelle, pour que le pipeline complet (sauvegarde → transfert → nettoyage, dans les deux sens) soit testé en conditions quasi réelles au fil des cycles horaires.

## Bilan

Les deux sens de la réplication croisée des sauvegardes (DC ↔ 01) sont en place : comptes dédiés, clés restreintes par `rrsync`, scripts de transfert incrémentaux avec gestion d'erreur, scripts de nettoyage locaux (la restriction `rrsync -wo` empêchant tout nettoyage à distance), cronjobs décalés pour enchaîner sauvegarde → transfert → nettoyage sans collision, et logs horodatés pour suivre chaque passage.

## Prochaine étape
- **Vérification en conditions réelles** : laisser tourner un ou plusieurs cycles horaires complets (dans les deux sens) et confirmer via les logs et `grep CRON /var/log/syslog` que tout s'enchaîne bien sans intervention manuelle.
- **Phase D** : test de restauration réelle (reste à faire, mis de côté pour l'instant).
