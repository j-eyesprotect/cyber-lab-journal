[pare-feu-ufw-ssh.md](https://github.com/user-attachments/files/35877403/pare-feu-ufw-ssh.md)

# Pare-feu (UFW) — restriction de l'accès SSH

## Contexte

Les connexions SSH croisées entre Ubuntu-DC et Ubuntu-01 (utilisées pour les transferts automatiques de sauvegarde via `rrsync`, voir [[04-script-transfert-auto-et-cronjob]]) passent par le réseau interne CYBER-LAB (`192.168.10.0/24`). Jusqu'ici, le port SSH (22/tcp) était ouvert à n'importe quelle IP (`Anywhere`) sur les deux serveurs, ce qui est plus permissif que nécessaire.

Objectif : restreindre le port 22/tcp au strict nécessaire, sans casser :
- les connexions SSH croisées DC ↔ 01 (sauvegardes),
- l'accès SSH d'administration personnel (PC Windows, via un réseau séparé),
- les services déjà autorisés (Samba sur DC, syslog sur 01).

## Architecture réseau des deux serveurs

Chaque machine dispose de deux interfaces réseau :

| Machine | Interface | Réseau | Rôle |
|---|---|---|---|
| Ubuntu-DC | enp0s3 | 192.168.10.10/24 | Réseau interne CYBER-LAB (DC, 01, Client) |
| Ubuntu-DC | enp0s8 | 192.168.56.10/24 | Réseau d'administration (accès SSH perso depuis Windows) |
| Ubuntu-01 | enp0s3 | 192.168.10.20/24 | Réseau interne CYBER-LAB |
| Ubuntu-01 | enp0s8 | 192.168.56.20/24 | Réseau d'administration |

L'administrateur se connecte toujours en SSH via le réseau `192.168.56.0/24`, jamais directement via `192.168.10.0/24`.

## État initial (avant modification)

**Ubuntu-DC :**
```
sudo ufw status verbose

Status: active
Default: deny (incoming), allow (outgoing), disabled (routed)

To                         Action      From
--                         ------      ----
22/tcp                     ALLOW IN    Anywhere
137,138/udp (Samba)        ALLOW IN    Anywhere
139,445/tcp (Samba)        ALLOW IN    Anywhere
22/tcp (v6)                ALLOW IN    Anywhere (v6)
137,138/udp (Samba (v6))   ALLOW IN    Anywhere (v6)
139,445/tcp (Samba (v6))   ALLOW IN    Anywhere (v6)
```

**Ubuntu-01 :**
```
sudo ufw status verbose

Status: active
Default: deny (incoming), allow (outgoing), disabled (routed)

To                         Action      From
--                         ------      ----
22/tcp                     ALLOW IN    Anywhere
514/udp                    ALLOW IN    192.168.10.0/24
22/tcp (v6)                ALLOW IN    Anywhere (v6)
```

## Commandes exécutées

**Sur Ubuntu-DC :**
```bash
sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp
sudo ufw allow from 192.168.10.0/24 to any port 22 proto tcp
sudo ufw delete allow 22/tcp
```

**Sur Ubuntu-01 :**
```bash
sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp
sudo ufw allow from 192.168.10.0/24 to any port 22 proto tcp
sudo ufw delete allow 22/tcp
```

Les règles Samba (DC) et la règle `514/udp` (01) n'ont pas été touchées.

## Choix fait : ouverture à tout le `192.168.10.0/24` plutôt qu'à la seule IP partenaire

L'idée de départ était de n'autoriser, sur le réseau CYBER-LAB, que l'IP précise du serveur partenaire (192.168.10.20 pour DC, 192.168.10.10 pour 01), afin de restreindre le SSH aux seules connexions croisées DC ↔ 01. Dans la pratique, le choix a été fait d'autoriser tout le sous-réseau `192.168.10.0/24` plutôt qu'une IP unique.

Conséquence : n'importe quelle machine du réseau interne CYBER-LAB (y compris Ubuntu-Client, ou toute future VM ajoutée sur ce segment) peut désormais se connecter en SSH sur DC et sur 01, pas seulement le partenaire de sauvegarde. Ce n'est pas une erreur technique — le réseau CYBER-LAB reste un environnement isolé et de confiance — mais c'est un compromis volontaire, moins strict que le principe du moindre privilège visé au départ. À resserrer plus tard si besoin, en remplaçant la règle `192.168.10.0/24` par les deux règles ciblées (une par serveur partenaire).

Sur Ubuntu-DC, la règle `192.168.10.20` est de fait redondante avec `192.168.10.0/24` (elle est déjà couverte), mais n'a pas été supprimée.

## Vérification

Les règles UFW s'appliquent immédiatement (pas besoin de redémarrer le service — `ufw allow`/`ufw delete` modifient directement le pare-feu actif ; un redémarrage ne serait utile qu'après une modification manuelle des fichiers sous `/etc/ufw/`).

Test réalisé : nouvelle connexion SSH depuis le PC Windows vers les deux machines via `192.168.56.x`, en gardant la session SSH existante ouverte en parallèle par sécurité (pour pouvoir revenir en arrière si le nouvel essai échouait). Connexion réussie sur les deux VM.

## Bilan

- Port 22/tcp n'est plus ouvert à `Anywhere` sur aucune des deux machines.
- Accès SSH d'administration personnel préservé via `192.168.56.0/24`.
- Connexions SSH croisées DC ↔ 01 (sauvegardes) toujours fonctionnelles, via `192.168.10.0/24`.
- Services Samba et syslog non impactés.
- Choix de sécurité volontaire : ouverture au sous-réseau entier plutôt qu'aux seules IP partenaires, jugée acceptable dans un réseau interne isolé. Piste d'amélioration : remplacer par les deux règles ciblées par IP si le niveau de confiance du réseau venait à changer.
