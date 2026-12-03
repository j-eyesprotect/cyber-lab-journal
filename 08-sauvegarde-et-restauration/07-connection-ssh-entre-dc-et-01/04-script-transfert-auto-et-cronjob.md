
[04-script-transfert-auto-et-cronjob.md](https://github.com/user-attachments/files/35824634/04-script-transfert-auto-et-cronjob.md)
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
