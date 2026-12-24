#!/bin/bash
echo "===== $(date '+%F %T') - simulation d'activité entreprise ====="

DEPARTEMENTS=(commerciaux administration direction informatique)
DEPT=${DEPARTEMENTS[$RANDOM % 4]}
DOSSIER=/srv/entreprise/$DEPT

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
