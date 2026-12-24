---
tags: [TSSR, script, bash, cron, sauvegarde]
---

# simulation-activité-entreprise.sh : faire vivre les dossiers de l'entreprise

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

Sans utilisateurs réels, les dossiers de l'entreprise ne changent jamais et les sauvegardes n'ont rien à faire. Ce script simule leur activité : toutes les 5 minutes, il crée, modifie ou supprime un fichier `sim_` dans un service tiré au sort.

- Machine : `Ubuntu-DC`
- Emplacement : `/usr/local/bin/simulation-activité-entreprise.sh`
- Copie dans le Vault : `Scripts/ubuntu-dc/`

## La chaîne complète

| Ordre | Script | Quand | Rôle |
|---|---|---|---|
| 1 | [[simulation-activité-entreprise]] | toutes les 5 min | fait changer les dossiers |
| 2 | [[save-backups-entreprise]] | chaque heure à :00 | sauvegarde ce qui a changé |
| 3 | [[transfert-vers-01]] | chaque heure à :05 | `Ubuntu-DC` envoie une copie à `Ubuntu-01` |

## La règle anti-remplissage

Si l'action tirée est « créer » et que le dossier contient **déjà 5 fichiers `sim_` ou plus**, le script supprime un fichier à la place.

## Lancer à la main

```bash
sudo /usr/local/bin/simulation-activité-entreprise.sh
```

## Automatisation (crontab de root)

```text
*/5 * * * * /usr/local/bin/simulation-activité-entreprise.sh >> /var/log/simulation-activité-entreprise.log 2>&1
```
`>>` ajoute à la fin du journal, `2>&1` y envoie aussi les erreurs.

## Le script, commenté

```bash
#!/bin/bash
echo "===== $(date '+%F %T') - simulation d'activité entreprise ====="

# Liste des 4 services, puis tirage au sort de l'un d'eux (% 4 : un nombre de 0 à 3)
DEPARTEMENTS=(commerciaux administration direction informatique)
DEPT=${DEPARTEMENTS[$RANDOM % 4]}
DOSSIER=/srv/entreprise/$DEPT

# Tirage au sort d'une action parmi 3
ACTIONS=(creer modifier supprimer)
ACTION=${ACTIONS[$RANDOM % 3]}

# Si on doit créer mais que le dossier a déjà 5 fichiers sim_ ou plus,
# on force une suppression à la place pour éviter de le remplir à l'infini.
if [ "$ACTION" = "creer" ]; then
    NB_SIM=$(ls -1 "$DOSSIER" | grep -c '^sim_')
    if [ "$NB_SIM" -ge 5 ]; then
        ACTION=supprimer
    fi
fi

# Selon l'action tirée, un des trois blocs est exécuté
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

## Les notions

| Écriture | Signification |
|---|---|
| `(a b c)` | tableau : une liste de valeurs |
| `$RANDOM % 4` | reste de la division d'un nombre au hasard par 4 |
| `grep -c '^sim_'` | compte les noms qui commencent par `sim_` |
| `shuf -n 1` | prend une ligne au hasard |
| `case ... esac` | choisit un bloc selon la valeur |
| `-n "$CIBLE"` | vrai si la variable n'est pas vide |
| `chgrp --reference` | donne au fichier le même groupe que le dossier |

## Résultats obtenus (24/12/2026)

Trois lancements à la main, trois tirages différents :

![Trois lancements manuels](img/simulation-manuel.png)

Journal des lancements automatiques :

![Journal écrit par cron](img/simulation-log-cron.png)
