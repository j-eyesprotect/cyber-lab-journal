# Sauvegarde des logs centralisés (Ubuntu-01)

## Contexte

Ubuntu-01 héberge le serveur de logs centralisés (rsyslog), qui reçoit les logs d'Ubuntu-DC et d'Ubuntu-Client dans `/var/log/remote/` (voir `06-logging-centralise/`).

Contrairement à Ubuntu-DC (qui gère 4 dossiers de départements liés aux groupes Active Directory), Ubuntu-01 ne possède qu'**une seule source à sauvegarder** : `/var/log/remote/`. Pas de Samba/AD/winbind nécessaire ici, puisque le groupe utilisé (`adm`) est un groupe Linux local standard, pas un groupe AD.

L'objectif est de reprendre exactement la même logique de sauvegarde que sur Ubuntu-DC (arborescence/permissions → script de copie → détection de changement → rotation → cronjob), mais adaptée à une seule section au lieu de 4.

## 1. Arborescence et permissions

Création du dossier de destination des sauvegardes :

```bash
sudo mkdir -p /var/backups/logs-remote
sudo chgrp adm /var/backups/logs-remote
sudo chmod 2750 /var/backups/logs-remote
```

- `chgrp adm` : le dossier appartient au groupe `adm`, le même groupe que les fichiers de logs source.
- `chmod 2750` : le bit SGID (le `2` devant) permet à tout fichier ou sous-dossier créé à l'intérieur d'hériter automatiquement du groupe `adm`, sans avoir besoin de le forcer à chaque sauvegarde.

Vérification :

```bash
ls -ld /var/backups/logs-remote/
drwxr-s--- 2 root adm 4096 Dec  1 11:25 /var/backups/logs-remote/
```

Le `s` à la place du `x` du groupe confirme que le SGID est actif.

## 2. Script de sauvegarde (copie + condition + rotation)

Contrairement à Ubuntu-DC où il fallait répéter le bloc pour chaque département, ici une seule section suffit. Le script reprend le même schéma que celui d'Ubuntu-DC (voir `01` à `04`) : un dossier horodaté par sauvegarde, une sauvegarde déclenchée uniquement s'il y a eu un changement, et une rotation qui ne garde que les 5 versions les plus récentes.

Fichier : `/usr/local/bin/save-logs-auto.sh`

```bash
#!/bin/bash
echo "===== Save Backups Logs ====="

DEST=/var/backups/logs-remote/$(date +%F_%H-%M-%S)
if [ ! -f /var/backups/logs-remote/.last_backup ] || [ -n "$(find /var/log/remote -newer /var/backups/logs-remote/.last_backup)" ]; then
        echo "Changement détecté sur logs-remote, sauvegarde en cours"
        cp -r /var/log/remote/. $DEST
        chgrp adm $DEST
        chmod 2750 $DEST
        touch /var/backups/logs-remote/.last_backup
else
        echo "Aucun changement sur logs-remote, backup ignoré"
fi

COUNT=$(ls -1t /var/backups/logs-remote | wc -l)
if [ "$COUNT" -gt 5 ]; then
        ls -1t /var/backups/logs-remote/ | tail -n +6 | while read -r ancien; do
                rm -rf /var/backups/logs-remote/$ancien
        done
fi
```

Explications :
- `DEST` : un nouveau dossier nommé par date/heure (`AAAA-MM-JJ_HH-MM-SS`), pour ne jamais écraser une sauvegarde précédente.
- Le `if` compare la date du marqueur `.last_backup` à la date de dernière modification des fichiers dans `/var/log/remote` (via `find -newer`). S'il n'y a pas eu de changement depuis la dernière sauvegarde, le script ne fait rien (`backup ignoré`).
- `chgrp`/`chmod` sur `$DEST` : sécurité supplémentaire (le SGID du dossier parent suffit déjà à faire hériter le groupe `adm`, mais on le fixe explicitement).
- `touch` remet à jour le marqueur `.last_backup` après chaque sauvegarde réelle.
- Le bloc `COUNT` compte le nombre de dossiers horodatés ; au-delà de 5, les plus anciens (`tail -n +6` sur un tri du plus récent au plus ancien) sont supprimés.

Droits appliqués sur le script lui-même :

```bash
sudo chmod 750 /usr/local/bin/save-logs-auto.sh
```

Volontairement restreint à `750` (pas `755`) : seuls le propriétaire (`root`) et le groupe peuvent l'exécuter, personne d'autre.

## 3. Test en conditions réelles

Premier lancement manuel :

```bash
sudo /usr/local/bin/save-logs-auto.sh
```

Résultat : création du marqueur `.last_backup` et d'un dossier horodaté, avec les bonnes permissions héritées par SGID :

```
drwxr-s--- 3 root adm  4096 Dec  1 12:09 .
-rw-r--r-- 1 root adm     0 Dec  1 12:09 .last_backup
drwxr-s--- 2 root adm  4096 Dec  1 12:09 2026-12-01_12-09-09
```

Contenu du dossier de sauvegarde vérifié : tous les fichiers de logs (`ubuntu-client.log*`, `ubuntu-dc.log*`, y compris les archives compressées par logrotate) sont bien présents, avec le groupe `adm` correctement hérité.

## 4. Automatisation via cron

```bash
sudo crontab -e
```

Ligne ajoutée :

```
0 * * * * /usr/local/bin/save-logs-auto.sh
```

Vérification :

```bash
sudo crontab -l
0 * * * * /usr/local/bin/save-logs-auto.sh
```

Même logique que sur Ubuntu-DC : une exécution toutes les heures, chemin absolu obligatoire, et le script étant déjà exécutable (`chmod 750`), aucun besoin de préfixer la ligne avec `bash`.

## Bilan

La logique de sauvegarde mise en place sur Ubuntu-DC (arborescence/permissions, script conditionnel, rotation à 5 versions, cron horaire) a été reproduite avec succès sur Ubuntu-01, adaptée à une source unique (`/var/log/remote/`) plutôt qu'à 4 départements. Testée manuellement et validée via cron en conditions réelles.
