---
title: Labo pratique — Serveur web HTTP/HTTPS
aliases: [labo HTTP-HTTPS, exercice serveur web, labo Apache Let's Encrypt]
---

# Labo pratique — Serveur web HTTP/HTTPS

Mise en pratique du cours [[06 - Serveur web HTTP-HTTPS]] (théorie terminée le 21/12/2026) : monter un vrai serveur web sur une VM dédiée, avec un virtual host, un vrai certificat HTTPS via Let's Encrypt/certbot, puis HSTS.

[[TSSR-Index|← Index TSSR]]

## Exercice 1 — Préparation de la VM dédiée

**Objectif :** disposer d'une VM isolée, distincte du labo CYBER-LAB existant, pour ne faire courir aucun risque à l'entreprise fictive déjà en place (Samba, AD, logs centralisés).

### Clonage de la VM

VM créée par **clonage intégral** (Clone Intégral, pas Clone Lié) de `Ubuntu-01` dans VirtualBox, renommée `Ubuntu-websrv`. Options retenues dans l'assistant de clonage :
- **Clone intégral** : copie complète et indépendante du disque virtuel (contrairement au clone lié, qui reste dépendant du disque de la VM source).
- **Politique MAC "Inclure uniquement les adresses MAC de l'interface réseau NAT"** : régénère de nouvelles adresses MAC pour les cartes partagées avec d'autres VM (réseau interne CYBER-LAB, réseau host-only), afin d'éviter tout conflit d'adresse MAC avec `Ubuntu-01` sur ces réseaux. Seule la carte NAT (privée à chaque VM, sans lien avec les autres) garde son adresse MAC d'origine, sans risque de conflit.
- Noms de disque et UUID matériels régénérés (pratique standard et sûre pour un clone).

### Piège rencontré : conflit d'adressage IP hérité du clone

Le clone a hérité **tel quel** des adresses IP de la vraie VM `Ubuntu-01` (vérifié avec) :
```
ip a
```
Résultat observé (extrait) :
```
enp0s3: 192.168.10.20/24   (réseau interne CYBER-LAB)
enp0s8: 192.168.56.20/24   (réseau host-only)
enp0s9: 10.0.4.15/24 (dhcp) (réseau NAT)
```
Ces adresses (`.20`) sont identiques à celles de la vraie VM `Ubuntu-01`. Si les deux VM avaient tourné en même temps sur ces réseaux, cela aurait provoqué un conflit d'IP (et de MAC avant la correction ci-dessus). Vérifié qu'aucune autre VM n'était allumée au moment du clonage, donc aucun conflit actif, mais correction nécessaire avant toute mise en route simultanée future.

**Correction appliquée** : nouvelles adresses attribuées dans le fichier de configuration réseau Netplan :
```
sudo nano /etc/netplan/00-installer-config.yaml
```
(changement des adresses `192.168.10.20` → `192.168.10.60` et `192.168.56.20` → `192.168.56.60`), puis application à chaud, sans redémarrage :
```
sudo netplan apply
```
Vérifié ensuite avec `ip a` : les deux cartes concernées affichent bien les nouvelles adresses en `.60`.

### Adressage retenu pour `Ubuntu-websrv`

| Carte | Rôle | Adresse |
|---|---|---|
| `enp0s3` | Réseau interne CYBER-LAB | `192.168.10.60/24` |
| `enp0s8` | Réseau host-only (administration depuis le PC hôte) | `192.168.56.60/24` |
| `enp0s9` | Carte NAT (accès Internet sortant) | DHCP (attribuée automatiquement par VirtualBox) |

Convention de numérotation du labo CYBER-LAB (réseau interne `192.168.10.0/24`) : `.10` Ubuntu-DC, `.20` Ubuntu-01, `.30` Ubuntu-Client, `.40` Win-Client, `.50` WIN-AD-DC01, `.60` `Ubuntu-websrv` (cette VM).

- Compte admin local conservé tel quel (`admin01`), pas de changement jugé nécessaire pour une VM isolée dédiée à cet exercice (mot de passe renforcé plus tard, voir Exercice 5).
- Carte NAT confirmée fonctionnelle (accès Internet, mise à jour système lancée avec succès via `apt update && apt upgrade`).

## Exercice 2 — Hostname et résolution de noms locale

Changement du nom d'hôte système (persistant, contrairement à la commande `hostname` seule qui ne tient que jusqu'au redémarrage) :
```
sudo hostnamectl set-hostname ubuntu-websrv
```

Mise à jour de la résolution de noms statique locale :
```
sudo nano /etc/hosts
```
- Ligne `127.0.1.1` passée de `ubuntu-01` à `ubuntu-websrv` (reflète le nouveau hostname).
- Entrées ajoutées pour les autres machines du labo CYBER-LAB :
```
192.168.10.10   ubuntu-dc
192.168.10.20   ubuntu-01
192.168.10.30   ubuntu-client
192.168.10.40   win-client
192.168.10.50   win-serv-ad
```

**Point à noter (pas bloquant) :** ces entrées dans `/etc/hosts` sont une résolution de noms **statique**, locale à cette seule machine, pas une vraie requête DNS. Le vrai service DNS du labo CYBER-LAB tourne sur `WIN-AD-DC01` (`192.168.10.50`, voir cours [[04 - DHCP-DNS|DHCP/DNS]]). `Ubuntu-DC` est configuré pour l'interroger (`nameservers: 192.168.10.50` dans son netplan), mais ce clone (hérité de `Ubuntu-01`) n'a pas ce réglage et ne connaît donc les autres machines que via ce fichier `/etc/hosts` manuel. Fonctionne très bien pour l'usage actuel, amélioration possible plus tard si besoin de résolution dynamique.

## Exercice 3 — Authentification SSH par clé depuis le PC hôte Windows

Génération d'une paire de clés dédiée, côté PC hôte (PowerShell) :
```
ssh-keygen -t ed25519 -C "ubuntu-websrv" -f id_ed25519_websrv
```
- `-t ed25519` : algorithme de clé moderne et performant (par rapport à RSA, plus ancien).
- `-C` : commentaire libre pour identifier la clé.
- `-f` : nom du fichier de clé généré.
- Passphrase ajoutée volontairement (contrairement à certaines clés internes sans passphrase) : cette VM sera plus tard exposée sur Internet, une clé privée volée sans passphrase serait immédiatement utilisable par un attaquant.

Dépôt de la clé publique sur la VM, via une première connexion SSH classique par mot de passe (le temps de cette seule opération) :
```
Get-Content id_ed25519_websrv.pub | ssh admin01@192.168.56.60 "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```
- `Get-Content ... | ssh ...` : envoie le contenu de la clé publique dans la commande exécutée à distance sur la VM.
- `mkdir -p ~/.ssh && chmod 700 ~/.ssh` : crée le dossier `.ssh` s'il n'existe pas, avec les droits stricts qu'exige SSH (seul le propriétaire peut y accéder).
- `cat >> ~/.ssh/authorized_keys` : ajoute la clé publique reçue à la liste des clés autorisées.
- `chmod 600 ~/.ssh/authorized_keys` : restreint ce fichier en lecture/écriture au seul propriétaire (SSH refuse de faire confiance à un fichier de clés trop permissif).
- Cible l'adresse **host-only** (`192.168.56.60`), seule carte de cette VM réellement joignable depuis le PC hôte physique (la carte interne CYBER-LAB ne l'est pas, par conception).

**Incident de diagnostic :** première tentative échouée, avant même la demande de mot de passe :
```
ssh: connect to host 192.168.56.60 port 22: Permission denied
```
Diagnostic par étapes (`ping 192.168.56.60` depuis le PC hôte, `ipconfig` côté PC) : cause identifiée comme le VPN personnel de Fatal_Rat (ProtonVPN), actif sur le PC hôte au moment du test. De nombreux VPN avec kill switch bloquent par défaut tout trafic ne passant pas par le tunnel, y compris vers un réseau privé local comme `192.168.56.0/24`, sans lien avec Internet. Résolu en coupant le VPN le temps de la connexion (option à creuser plus tard si besoin : réglage "autoriser les connexions LAN"/split tunneling de ProtonVPN, pour éviter de couper le VPN à chaque fois).

Connexion par clé testée et fonctionnelle :
```
ssh -i id_ed25519_websrv admin01@192.168.56.60
```
Authentification par passphrase de la clé, plus par mot de passe de la VM.

**Phase 0 (préparation de la VM) terminée.**

## Exercice 4 — Connectivité de base et diagnostic CGNAT

### Phase 1 — Connectivité de base

```
curl -I https://www.google.com
```
`-I` récupère uniquement les en-têtes HTTP de la réponse (pas tout le contenu de la page), suffisant pour vérifier que la connexion aboutit. Résultat : `HTTP 200`, confirmant à la fois la résolution DNS sortante et l'accès HTTPS depuis la VM.

### Phase 2 — Diagnostic de joignabilité publique (CGNAT)

```
curl ifconfig.me
```
Cette commande interroge un service externe qui renvoie l'adresse IP publique telle qu'il la voit — c'est-à-dire l'IP réellement visible depuis Internet, après toutes les couches de NAT éventuelles. Résultat : une adresse commençant par `90.120.`.

Pourquoi c'est important : la plage réservée au CGNAT (Carrier-Grade NAT, un NAT appliqué par le FAI lui-même, qui empêcherait toute redirection de port) est `100.64.0.0/10`. Une adresse en `90.120.x.x` est une plage publique classique attribuée par Orange, donc hors CGNAT.

**Confirmation obtenue directement par un technicien Orange** (suite à un incident sans rapport : coupure de connexion Internet le temps d'une manipulation sur la Livebox, résolue par un appel au support) : l'adresse WAN vue côté FAI correspond exactement à celle renvoyée par `ifconfig.me`. **Pas de CGNAT, confirmé avec certitude.** Un vrai certificat Let's Encrypt sera donc possible, sous réserve de configurer correctement la redirection de port (Phase 5).

**Phases 0 à 2 entièrement terminées.**

## Exercice 5 — Installation du serveur web (Apache)

Installation du paquet :
```
sudo apt install apache2
```
`apt install` télécharge le paquet Apache et ses dépendances depuis les dépôts Ubuntu, les installe, et configure le service pour démarrer automatiquement au prochain redémarrage.

Vérification de l'état du service :
```
sudo systemctl status apache2
```
Résultat obtenu (extrait) :
```
● apache2.service - The Apache HTTP Server
     Loaded: loaded (/usr/lib/systemd/system/apache2.service; enabled; preset: enabled)
     Active: active (running) since Mon 2026-12-21 17:18:07 UTC; 34s ago
   Main PID: 27897 (apache2)
```
Service bien `active (running)` et `enabled` (démarrage automatique au boot confirmé).

Avertissement observé dans les logs du service :
```
AH00558: apache2: Could not reliably determine the server's fully qualified domain name
```
Sans gravité : Apache ne connaît pas encore de nom de domaine officiel pour lui-même (pas de directive `ServerName` définie globalement). Réglé proprement à l'Exercice 6 (virtual host), qui définit un `ServerName`.

Test local de fonctionnement :
```
curl -I http://localhost
```
Résultat obtenu :
```
HTTP/1.1 200 OK
Date: Mon, 21 Dec 2026 17:23:23 GMT
Server: Apache/2.4.66 (Ubuntu)
Content-Type: text/html
```
Confirme que le serveur répond bien sur le port 80 de la machine elle-même (page par défaut Apache/Ubuntu).

Renforcement du mot de passe du compte admin, avant que la VM ne soit davantage exposée vers l'extérieur :
```
sudo passwd admin01
```
Commande interactive (demande le nouveau mot de passe deux fois), rien à passer en argument. Résultat :
```
passwd : mot de passe mis à jour avec succès
```

**Phase 3 terminée.**

## Exercice 6 — Virtual host dédié

### Document root dédié

```
sudo mkdir -p /var/www/ubuntu-websrv/html
```
`mkdir -p` crée le dossier `/var/www/ubuntu-websrv/html` et son parent si besoin. Vérification des droits :
```
ls -ld /var/www/ubuntu-websrv/html/
```
Résultat :
```
drwxr-xr-x 2 root root 4096 Dec 21 17:29 /var/www/ubuntu-websrv/html/
```
Permissions `755`/`root:root` déjà correctes pour un site statique : Apache (utilisateur `www-data`) n'a besoin que de **lire** les fichiers, pas d'y écrire — aucun changement de droits nécessaire.

### Page de test

```
sudo nano /var/www/ubuntu-websrv/html/index.html
```
Contenu déposé :
```html
<!DOCTYPE html>
<html>
<head><title>Ubuntu-websrv</title></head>
<body>
<h1>Virtual host ubuntu-websrv.local actif</h1>
<p>Ceci est la page du virtual host dédié, pas la page par défaut d'Apache.</p>
</body>
</html>
```
Page volontairement différente de la page par défaut d'Apache, pour vérifier sans ambiguïté quel vhost répond aux tests.

### Fichier de configuration du virtual host

```
sudo nano /etc/apache2/sites-available/ubuntu-websrv.conf
```
Contenu déposé :
```apache
<VirtualHost *:80>
    ServerName ubuntu-websrv.local
    DocumentRoot /var/www/ubuntu-websrv/html

    ErrorLog ${APACHE_LOG_DIR}/ubuntu-websrv_error.log
    CustomLog ${APACHE_LOG_DIR}/ubuntu-websrv_access.log combined
</VirtualHost>
```
- `<VirtualHost *:80>` : ce bloc s'applique à toute requête arrivant sur le port 80, quelle que soit l'IP d'écoute.
- `ServerName` : nom que le client doit demander pour qu'Apache route vers ce vhost précis (corrige aussi l'avertissement FQDN de l'Exercice 5). Nom de test provisoire (`ubuntu-websrv.local`), à remplacer par le vrai nom DDNS obtenu à l'Exercice 7.
- `DocumentRoot` : dossier servi pour ce nom — notre dossier dédié, pas `/var/www/html`.
- `ErrorLog`/`CustomLog` : logs propres à ce site, séparés de ceux du site par défaut.

### Activation

```
sudo a2ensite ubuntu-websrv.conf
sudo a2dissite 000-default.conf
sudo systemctl reload apache2
```
- `a2ensite` crée un lien symbolique de `sites-available/` vers `sites-enabled/`, rendant la configuration active.
- `a2dissite` fait l'inverse pour le site par défaut, pour être certain que c'est bien notre vhost qui répond.
- `systemctl reload apache2` recharge la configuration sans couper le service (contrairement à `restart`).

Résultat obtenu :
```
Enabling site ubuntu-websrv.
Site 000-default disabled.
```

### Vérification

```
curl -H "Host: ubuntu-websrv.local" http://localhost
```
Le `Host:` explicite force le test du routage par nom (et pas seulement par le fait qu'il n'y a qu'un seul site actif). Résultat obtenu : le HTML de notre page personnalisée (`<h1>Virtual host ubuntu-websrv.local actif</h1>`), confirmant que le virtual host fonctionne correctement.

**Phase 4 terminée.** Suite : Exercice 7 (nom de domaine DDNS + redirection de port).
