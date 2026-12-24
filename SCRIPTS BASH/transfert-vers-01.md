---
tags: [TSSR, script, bash, cron, ssh, sauvegarde]
---

# transfert-vers-01.sh : envoyer les sauvegardes sur Ubuntu-01

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

Garde une copie des sauvegardes sur **une autre machine**. Si `Ubuntu-DC` est perdue, les données existent encore sur `Ubuntu-01`. C'est `Ubuntu-DC` qui envoie.

- Machine : `Ubuntu-DC` (envoie) vers `Ubuntu-01` (reçoit, compte `backupsync`)
- Emplacement : `/usr/local/bin/transfert-vers-01.sh`
- Arrivée : `/var/backups/received-from-dc/`
- Sécurisation de la clé avec `rrsync` : [[03-securisation-avec-rsync]]

## La chaîne complète

| Ordre | Script | Quand | Rôle |
|---|---|---|---|
| 1 | [[simulation-activité-entreprise]] | toutes les 5 min | fait changer les dossiers |
| 2 | [[save-backups-entreprise]] | chaque heure à :00 | sauvegarde ce qui a changé |
| 3 | [[transfert-vers-01]] | chaque heure à :05 | `Ubuntu-DC` envoie une copie à `Ubuntu-01` |

## Lancer à la main

`Ubuntu-01` doit être allumée.
```bash
sudo /usr/local/bin/transfert-vers-01.sh
```

## Automatisation (crontab de root)

```text
5 * * * * /usr/local/bin/transfert-vers-01.sh >> /var/log/transfert-vers-01.log 2>&1
```

## Le script, commenté

```bash
#!/bin/bash
echo "===== $(date '+%F %T') - Tranfert de sauvegarde automatisé par backupsync ====="

# Le même travail est répété pour chacun des 4 services
for DEPT in commerciaux administration direction informatique; do
    # La sauvegarde la plus récente (les noms sont des dates, la dernière est la plus neuve)
    DERNIER=$(ls -1 /var/backups/entreprise/$DEPT | grep -E '^[0-9]{4}-' | tail -n 1)
    MARKER=/var/backups/entreprise/$DEPT/.last_sent
    SRC=/var/backups/entreprise/$DEPT/$DERNIER

    # Envoyer seulement si jamais envoyé, ou si la sauvegarde est plus récente que le repère
    if [ ! -f "$MARKER" ] || [ "$SRC" -nt "$MARKER" ]; then
        echo "[$DEPT] Nouveau backup détecté : $DERNIER"
        # Copie par SSH avec la clé dédiée ; le repère n'est mis à jour que si la copie réussit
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

## Les notions

| Écriture | Signification |
|---|---|
| `for DEPT in ... ; do ... done` | boucle : répète le bloc pour chaque mot |
| `grep -E '^[0-9]{4}-'` | garde les noms qui commencent par une année |
| `fichier1 -nt fichier2` | `-nt` (newer than) : plus récent que |
| `rsync -av` | copie seulement ce qui manque ou a changé, et l'affiche |
| `-e "ssh -i clé"` | passe par SSH avec cette clé |

## Résultat obtenu (24/12/2026)

Envoi réussi pour les 4 services :

![Exécution du transfert](img/transfert-execution.png)

Vérification sur `Ubuntu-01` : la sauvegarde de 09:42 est arrivée.

![Sauvegardes reçues](img/transfert-recu-ubuntu-01.png)

## À savoir

`Ubuntu-01` affiche **6** sauvegardes alors que `Ubuntu-DC` n'en garde que 5 : `rsync` est lancé sans `--delete`, une suppression sur `Ubuntu-DC` n'est donc pas répercutée. C'est protecteur, mais le dossier grossirait sans nettoyage : sur `Ubuntu-01`, c'est le rôle de [[clean-backups-received-from-dc]]. Voir aussi [[clean-backups-received-from-01]].
