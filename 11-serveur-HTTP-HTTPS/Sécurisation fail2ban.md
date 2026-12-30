# Sécurisation du serveur web : fail2ban

**Contexte :** VM `ubuntu-websrv` (Ubuntu 26.04, VirtualBox) exposée sur Internet (ports 80 et 443), pare-feu ufw, Nginx en façade et Apache derrière sur `127.0.0.1:8080`. SSH par clé uniquement, depuis le PC hôte. Instantané de la VM pris avant de commencer (29/12/2026).

**fail2ban** lit les journaux et, quand une même adresse IP accumule trop d'échecs, la fait bloquer par le pare-feu pendant un certain temps. Une surveillance s'appelle un **jail**.

---

## 1. Installation (29/12/2026)

### État des lieux

```bash
apt policy fail2ban        # paquet installé ou non, et version disponible
sudo ufw status numbered   # règles du pare-feu avant modification
```

Résultat : fail2ban absent, version 1.1.0-9 disponible, SSH autorisé uniquement depuis `192.168.56.0/24`.

### Installation et vérification du service

```bash
sudo apt update && sudo apt upgrade && sudo apt install fail2ban
sudo systemctl status fail2ban
```

Résultat : service `active (running)` et `enabled` (il redémarre avec la VM).

### Ce qui est surveillé par défaut

```bash
sudo fail2ban-client status        # liste des jails actifs
sudo fail2ban-client status sshd   # détail du jail SSH
cat /etc/fail2ban/jail.d/defaults-debian.conf
```

- Un seul jail : `sshd`. Le site web (Nginx) n'est pas surveillé.
- Il lit le journal systemd (`backend = systemd`) et bannit via `nftables`.
- À l'installation : 0 échec, 0 adresse bannie.

---

## 2. Ne pas me bannir moi-même : `ignoreip`

### Repérer mes adresses

fail2ban bannit l'adresse **qui arrive**, c'est donc celle du client qu'il faut protéger, pas celle du serveur.

```bash
echo $SSH_CONNECTION                    # la 1re valeur est l'adresse vue pour SSH
sudo fail2ban-client get sshd ignoreip  # liste ignorée (vide au départ)
sudo ls -l /etc/fail2ban/               # pas de jail.local
sudo grep test- /var/log/nginx/journal-lab_access.log   # adresses vues par Nginx
```

Pour la dernière commande, j'ai d'abord ouvert des pages inexistantes (`/test-pc`, `/test-tel`) depuis mon PC et mon téléphone en Wi-Fi, pour les retrouver dans le journal. Mes adresses publiques ne sont pas notées ici.

### Configuration : `/etc/fail2ban/jail.local`

`jail.conf` peut être écrasé par une mise à jour, les réglages personnels vont donc dans `jail.local`.

```ini
[DEFAULT]
ignoreip = 127.0.0.1/8 ::1 192.168.56.1 ADRESSE_1 ADRESSE_2
```

- `[DEFAULT]` : vaut pour tous les jails.
- `127.0.0.1/8` et `::1` : la VM elle-même.
- `192.168.56.1` : le PC hôte.
- `ADRESSE_1`, `ADRESSE_2` : adresses vues par Nginx (masquées).

### Application et vérification

```bash
sudo fail2ban-client -t                 # teste la configuration
sudo systemctl reload fail2ban          # recharge le service
sudo fail2ban-client get sshd ignoreip  # relit la liste
```

- [x] Liste ignorée vérifiée après rechargement (29/12/2026)

**Piège rencontré :** au premier essai, la liste restait vide malgré un rechargement sans erreur. La cause était une faute de frappe dans `jail.local`. Après un changement, toujours relire la valeur réellement chargée.

### Adresses qui changent : utiliser le nom de domaine

L'adresse publique de ma box change. `ignoreip` accepte aussi un nom de domaine, et celui de DuckDNS est déjà tenu à jour par mon script. Les adresses publiques sont remplacées par le nom :

```ini
ignoreip = 127.0.0.1/8 ::1 192.168.56.1 journal-lab.duckdns.org
```

- Vérifié avec `sudo fail2ban-client get sshd ignoreip` : `127.0.0.0/8`, `journal-lab.duckdns.org`, `192.168.56.1` et `::1`.
- Le téléphone en 4G n'est volontairement pas ignoré : il servira à tester le bannissement.

---

## 3. Règle Nginx contre les requêtes malveillantes

### Le filtre : `/etc/fail2ban/filter.d/nginx-malveillant.conf`

```ini
[Definition]
failregex = ^<HOST> \S+ \S+ \[[^\]]*\] "[^"]*(ViewLog\.asp|rm\+-rf)[^"]*"
            ^<HOST> \S+ \S+ \[[^\]]*\] "PROPFIND [^"]*"
            ^<HOST> \S+ \S+ \[[^\]]*\] "[^"]*" 400 
ignoreregex =
```

`<HOST>` désigne l'adresse à bannir. Les trois motifs visent les requêtes contenant `ViewLog.asp` ou `rm+-rf`, la méthode `PROPFIND` et les rejets en `400`. Les `404` ne sont pas visés.

### Test sans bannir (29/12/2026)

```bash
sudo fail2ban-regex /var/log/nginx/journal-lab_access.log /etc/fail2ban/filter.d/nginx-malveillant.conf --print-all-matched
```

Résultat : 30 lignes reconnues sur 300, toutes venant de robots après relecture (scanners, tentatives d'injection de commandes, octets illisibles envoyés au serveur web).

---

### Activation du jail (29/12/2026)

Ajouté dans `/etc/fail2ban/jail.local`, sous la section `[DEFAULT]` :

```ini
[nginx-malveillant]
enabled = true
filter = nginx-malveillant
logpath = /var/log/nginx/journal-lab_access.log
backend = auto
port = http,https
maxretry = 2
findtime = 10m
bantime = 1d
```

2 fautes en 10 minutes entraînent un bannissement d'un jour sur les ports 80 et 443.

```bash
sudo fail2ban-client -t
sudo systemctl reload fail2ban
sudo fail2ban-client status nginx-malveillant
```

Résultat : jail actif, 5 fautes repérées, 2 adresses bannies.

---

## 4. Variante : trop de `404` en peu de temps (30/12/2026)

### Le filtre : `/etc/fail2ban/filter.d/nginx-404.conf`

```ini
[Definition]
failregex = ^<HOST> \S+ \S+ \[[^\]]*\] "[^"]*" 404
ignoreregex =
```

**Piège rencontré :** avec `[Définition]` (accent), le test répondait `No failure-id group`. La rubrique n'était pas reconnue. Il faut écrire `[Definition]`.

### Le jail essayé

Seuil large et bannissement court (`maxretry = 500`, `findtime = 10m`, `bantime = 3m`). Jail chargé et `404` bien comptées, aucun bannissement.

### Décision : désactivé (`enabled = false`)

Le filtre ne fait que reconnaître les lignes, c'est le jail qui décide de bannir. Un outil de découverte de pages comme Dirb, relancé après un bannissement, repartirait du début et serait bloqué au même endroit. Les requêtes malveillantes sont déjà traitées par `nginx-malveillant`. Le bloc est conservé, désactivé.

---

## 5. Test réel depuis le téléphone en 4G (30/12/2026)

Aucun outil d'attaque nécessaire : un navigateur suffit. Le Wi-Fi du téléphone est coupé, pour ne pas sortir par la box (ignorée).

1. Ouvrir le site : il s'affiche.
2. Ouvrir deux fois `https://journal-lab.duckdns.org/ViewLog.asp` : deux fautes, le seuil de `nginx-malveillant`.
3. L'adresse du téléphone est bannie.

### Vérifier le bannissement

```bash
sudo fail2ban-client status nginx-malveillant
```

### Retrouver son adresse parmi les bannies

```bash
sudo grep "GET /ViewLog.asp" /var/log/nginx/journal-lab_access.log
```

L'adresse est au début de la ligne, le nom du téléphone ou du navigateur à la fin. Les robots observés utilisaient plutôt `POST /cgi-bin/ViewLog.asp`.

### Débannir

```bash
sudo fail2ban-client set nginx-malveillant unbanip ADRESSE
```

Résultat : bannissement déclenché par le téléphone, puis adresse débannie.

---

## 6. Récapitulatif

### État final

| Jail | Surveille | Seuil | Durée du ban | État |
|---|---|---|---|---|
| `sshd` | journal systemd (SSH) | réglages par défaut | réglage par défaut | actif |
| `nginx-malveillant` | journal d'accès Nginx | 2 fautes en 10 min | 1 jour | actif |
| `nginx-404` | journal d'accès Nginx | 500 fautes en 10 min | 3 min | désactivé |

### `/etc/fail2ban/jail.local` complet

```ini
[DEFAULT]
ignoreip = 127.0.0.1/8 ::1 192.168.56.1 journal-lab.duckdns.org

[nginx-malveillant]
enabled = true
filter = nginx-malveillant
logpath = /var/log/nginx/journal-lab_access.log
backend = auto
port = http,https
maxretry = 2
findtime = 10m
bantime = 1d

[nginx-404]
enabled = false
filter = nginx-404
logpath = /var/log/nginx/journal-lab_access.log
backend = auto
port = http,https
maxretry = 500
findtime = 10m
bantime = 3m
```

### Créer ou modifier les fichiers

```bash
sudo nano /etc/fail2ban/jail.local
sudo nano /etc/fail2ban/filter.d/nginx-malveillant.conf
sudo nano /etc/fail2ban/filter.d/nginx-404.conf
```

### Appliquer après une modification

```bash
sudo fail2ban-client -t
sudo systemctl reload fail2ban
sudo fail2ban-client status
```

### Suivre en direct

```bash
sudo tail -n 0 -f /var/log/nginx/journal-lab_access.log /var/log/fail2ban.log
```

`Found` = faute repérée, `Ban` = adresse bloquée, `Unban` = blocage levé.

---

**Voir aussi :** [[Nginx-reverse-proxy|Nginx en reverse proxy]] · [[Sécurisation serveur web HTTP-HTTPS (durcissement Apache)|Durcissement Apache]] · [[00-Journal-GitHub|Journal GitHub]]
