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

**Phase 4 terminée.**

## Exercice 7 — Nom de domaine DDNS (DuckDNS)

**Objectif :** obtenir un nom de domaine pointant vers l'IP publique de la box, condition nécessaire pour qu'un certificat Let's Encrypt puisse être demandé (le challenge HTTP-01 vérifie un nom de domaine, pas une IP brute).

### Création du sous-domaine

Compte créé sur [duckdns.org](https://www.duckdns.org) (connexion via un compte existant, pas de nouveau compte dédié), sous-domaine choisi : **`journal-lab.duckdns.org`**.

**Sécurité du token :** DuckDNS fournit, avec le sous-domaine, un token personnel permettant de mettre à jour le pointage DNS à distance. Ce token est l'équivalent d'un mot de passe pour ce domaine — il a été noté uniquement dans un gestionnaire de mots de passe (KeePass), jamais dans un fichier texte en clair, jamais partagé, et ne figure nulle part dans cette documentation (y compris dans les extraits de commandes ci-dessous, remplacé par un espace réservé).

### Script de mise à jour automatique

```
mkdir ~/duckdns
nano ~/duckdns/duck.sh
```
Contenu (le vrai token remplace `TON_TOKEN_ICI`, jamais consigné ici) :
```bash
echo url="https://www.duckdns.org/update?domains=journal-lab&token=TON_TOKEN_ICI&ip=" | curl -k -o ~/duckdns/duck.log -K -
```
- La commande construit une URL contenant le domaine et le token, envoyée à DuckDNS via `curl`. Le paramètre `ip=` vide signifie "détecte automatiquement l'IP publique actuelle et mets à jour le pointage avec".
- `-k` : ignore une éventuelle erreur de certificat TLS côté client (pratique courante pour ce type de script léger).
- `-o ~/duckdns/duck.log` : écrit la réponse de DuckDNS (`OK` ou `KO`) dans un fichier log, pour vérification.

Droits restreints sur le script, puisqu'il contient le token :
```
chmod 700 ~/duckdns/duck.sh
```
`700` : lecture/écriture/exécution réservées au seul propriétaire, aucun accès pour les autres utilisateurs ou groupes.

Test manuel :
```
~/duckdns/duck.sh
cat ~/duckdns/duck.log
```
Résultat obtenu : `OK`, confirmant que le pointage `journal-lab.duckdns.org` → IP publique actuelle a bien été mis à jour côté DuckDNS.

### Planification en tâche cron

```
crontab -e
```
Ligne ajoutée au crontab de l'utilisateur :
```
*/5 * * * * ~/duckdns/duck.sh >/dev/null 2>&1
```
Exécute le script de mise à jour toutes les 5 minutes, pour que le pointage DNS suive tout changement d'IP publique côté Livebox. La redirection `>/dev/null 2>&1` évite que `cron` tente d'envoyer un mail de sortie à chaque exécution (aucun service mail configuré sur cette VM, ce qui générerait des erreurs inutiles).

Vérification :
```
crontab -l
```
Confirme que la tâche est bien enregistrée.

### Redirection de port côté VirtualBox (adaptateur NAT)

La VM est en réseau NAT (pas d'IP visible depuis le réseau domestique), il faut donc dire explicitement à VirtualBox de rediriger les ports reçus par le PC hôte vers la VM. Depuis une invite de commandes sur le **PC hôte** (pas dans la VM) :
```powershell
VBoxManage controlvm "Ubuntu-websrv" natpf3 "http,tcp,,80,,80"
VBoxManage controlvm "Ubuntu-websrv" natpf3 "https,tcp,,443,,443"
```
`natpf<N>` ajoute une règle de redirection sur l'adaptateur réseau n°`N` de la VM, à chaud (sans l'éteindre) — ici `natpf3` car la carte NAT de cette VM est le 3ᵉ adaptateur (`NIC 3`, à vérifier avec `VBoxManage showvminfo`, les cartes n'étant pas forcément dans le même ordre sur chaque VM). Syntaxe : `"nom_règle,protocole,ip_hôte,port_hôte,ip_vm,port_vm"` — les champs IP vides signifient "toutes les interfaces du PC hôte" côté hôte, et "l'IP NAT de la VM" côté VM. Effet : tout ce qui arrive sur le port 80/443 du PC hôte est transféré vers le port 80/443 de la VM.

Vérification (format machine-readable, plus fiable qu'un filtrage texte) :
```powershell
VBoxManage showvminfo "Ubuntu-websrv" --machinereadable | findstr "Forwarding"
```
Résultat obtenu :
```
Forwarding(0)="http,tcp,,80,,80"
Forwarding(1)="https,tcp,,443,,443"
```

### Diagnostic : le pare-feu UFW bloque le trafic

Premier test depuis le PC hôte (`http://localhost`) : site inaccessible. Diagnostic en couches, sans rustine, pour identifier la cause exacte avant de corriger quoi que ce soit.

**1. Capture réseau sur la VM**, pour voir si les requêtes arrivent au moins jusqu'à elle :
```
sudo tcpdump -i enp0s9 -vv port 80
```
![Capture tcpdump montrant des paquets SYN reçus mais jamais de réponse](img/02-diagnostic-tcpdump-port80.png)
> Les paquets **SYN** (première étape de la poignée de main TCP) arrivent bien sur la carte NAT (`enp0s9`), envoyés par `_gateway` (le moteur NAT de VirtualBox, qui relaie la requête du navigateur en se faisant passer pour la passerelle — comportement normal). Mais **aucune réponse** de la VM : les mêmes paquets sont réémis en boucle par l'émetteur, qui n'obtient jamais de `SYN-ACK`. Donc le trafic arrive à la carte réseau, mais n'est jamais traité plus loin.

**2. Apache écoute-t-il bien sur toutes les interfaces ?**
```
sudo ss -tlnp | grep ':80'
```
![Résultat ss montrant Apache en écoute sur *:80](img/03-diagnostic-ss-apache-listen.png)
> `ss -tlnp` liste les sockets en écoute (`-t` TCP, `-l` listening, `-n` sans résolution de noms, `-p` avec le process). Résultat : Apache écoute bien sur `*:80`, donc sur **toutes** les interfaces réseau de la VM, `enp0s9` comprise. Apache n'est pas en cause.

**3. Le pare-feu UFW** — jusque-là considéré inactif (voir Exercice 5), à reconfirmer :
```
sudo ufw status verbose
```
![Résultat ufw status verbose montrant le pare-feu actif, sans règle pour les ports 80/443](img/01-diagnostic-ufw-status.png)
> **Coupable trouvé.** UFW est bien `active`, politique par défaut `deny (incoming)`, et seules des règles pour `514/udp` (syslog) et `22/tcp` (SSH, restreintes aux sous-réseaux internes du labo) sont autorisées. **Aucune règle pour les ports 80 ou 443** : UFW bloque silencieusement (sans répondre, d'où l'absence de `SYN-ACK` vue au `tcpdump`) tout le trafic entrant sur ces ports.

### Correction : ouverture des ports 80 et 443

```
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
```
Contrairement aux règles SSH (restreintes aux sous-réseaux internes du labo par sécurité), ces deux règles autorisent les connexions **depuis n'importe où** (`Anywhere`, le comportement par défaut de `ufw allow` sans précision de source) : un serveur web public doit par nature accepter des connexions de n'importe quelle IP sur Internet.

Vérification :
```
sudo ufw status verbose
```
![Résultat ufw status verbose montrant les ports 80 et 443 désormais autorisés](img/04-verification-ufw-ports-ouverts.png)
> Les règles `80/tcp` et `443/tcp` apparaissent bien avec `ALLOW IN` depuis `Anywhere` (IPv4 et v6), en plus des règles SSH déjà en place.

### Test réussi depuis le PC hôte

`http://localhost` dans le navigateur du PC hôte :
![Page du virtual host affichée avec succès dans le navigateur](img/05-test-navigateur-reussi.png)
> La chaîne complète fonctionne : navigateur du PC hôte → redirection NAT VirtualBox → pare-feu UFW (ports ouverts) → Apache → virtual host `ubuntu-websrv.local`.

**Problème d'encodage repéré sur cette capture :** les caractères accentués s'affichaient mal (`dÃ©diÃ©` au lieu de `dédié`). Cause : la page ne déclarait pas son jeu de caractères, le navigateur devinait (mal) et interprétait les octets UTF-8 comme du Latin-1.

Correction apportée dans `/var/www/ubuntu-websrv/html/index.html`, ajout dans le `<head>` :
```html
<meta charset="UTF-8">
```
Cette balise indique explicitement au navigateur l'encodage du document, sans quoi il doit deviner. Rechargement de la page confirmé : accents correctement affichés.

### Redirection de port côté Livebox (dernier maillon)

Interface de gestion de la Livebox (`http://192.168.1.1`), section **Réseau → NAT/PAT**. Deux règles créées, redirigeant vers l'adresse locale du PC hôte (`192.168.1.11`, celui qui porte déjà la redirection VirtualBox NAT vers la VM) :

![Règles NAT/PAT créées sur la Livebox pour les ports 80 et 443](img/06-livebox-nat-pat-regles.png)

| Application/Service | Port interne | Port externe | Protocole | Équipement | IP externe |
|---|---|---|---|---|---|
| Web Server (HTTP) | 80 | 80 | TCP | PC hôte | Toutes |
| Secure Web Server (HTTPS) | 443 | 443 | TCP | PC hôte | Toutes |

- **Port externe** : ce que voit Internet (80/443, ports standards HTTP/HTTPS).
- **Port interne** : vers quel port la Livebox redirige en interne (ici identiques, mais ils pourraient différer).
- **Équipement** : la machine du réseau domestique ciblée — le PC hôte, qui porte lui-même la redirection VirtualBox NAT (`natpf3`) vers la VM.
- **IP externes autorisées : Toutes** : accessible depuis n'importe quelle IP sur Internet, nécessaire pour un serveur web public.

**Chaîne complète désormais en place :** Internet → Livebox (IP publique, NAT/PAT) → PC hôte (`192.168.1.11`) → VirtualBox NAT (`natpf3`) → VM `Ubuntu-websrv` → pare-feu UFW (ports 80/443 ouverts) → Apache → virtual host.

### Vérification de la joignabilité externe réelle

Test décisif : accès à `http://journal-lab.duckdns.org` depuis un téléphone en **4G, Wi-Fi coupé** (donc un vrai trajet par Internet, pas par le réseau domestique) :

![Site accessible depuis un téléphone en 4G, Wi-Fi coupé](img/07-test-externe-4g-reussi.png)
> Page du virtual host affichée avec succès. Toute la chaîne fonctionne de bout en bout, depuis un point d'accès réellement extérieur au réseau domestique.

**Phase 5 (nom de domaine + redirection de port) entièrement terminée.** Le port 80 étant réellement joignable depuis Internet via `journal-lab.duckdns.org`, la condition du challenge HTTP-01 de Let's Encrypt est remplie.

## Exercice 8 — Certbot / Let's Encrypt

**Objectif :** obtenir un vrai certificat HTTPS, reconnu par les navigateurs, pour `journal-lab.duckdns.org`.

### Mise à jour du virtual host

Le `ServerName` du virtual host, jusque-là une valeur de test, remplacé par le vrai nom de domaine (nécessaire pour que certbot identifie le bon virtual host à modifier) :
```
sudo nano /etc/apache2/sites-available/ubuntu-websrv.conf
```
```
ServerName journal-lab.duckdns.org
```
```
sudo systemctl reload apache2
```
Vérifié avec `curl -I http://journal-lab.duckdns.org` → `HTTP/1.1 200 OK`, servi par le bon virtual host.

### Installation de certbot

```
sudo apt install certbot python3-certbot-apache
```
- `certbot` : l'outil principal, qui gère la demande, l'installation et le renouvellement des certificats Let's Encrypt.
- `python3-certbot-apache` : plugin permettant à certbot de lire et modifier automatiquement la configuration Apache (création du virtual host HTTPS, insertion du certificat), sans configuration manuelle.

### Obtention du certificat

```
sudo certbot --apache -d journal-lab.duckdns.org
```
- `--apache` : utilise le plugin Apache pour détecter et modifier automatiquement le virtual host correspondant au domaine.
- `-d journal-lab.duckdns.org` : domaine pour lequel demander le certificat.

Commande interactive : adresse e-mail renseignée (pour les alertes Let's Encrypt en cas d'échec du renouvellement automatique), conditions d'utilisation acceptées.

![Résultat de certbot confirmant l'obtention du certificat](img/08-certbot-certificat-obtenu.png)

Résultat obtenu (extrait) :
```
Successfully received certificate.
Certificate is saved at: /etc/letsencrypt/live/journal-lab.duckdns.org/fullchain.pem
Key is saved at:         /etc/letsencrypt/live/journal-lab.duckdns.org/privkey.pem
This certificate expires on 2027-03-22.
Certbot has set up a scheduled task to automatically renew this certificate in the background.

Deploying certificate
Successfully deployed certificate for journal-lab.duckdns.org to /etc/apache2/sites-available/ubuntu-websrv-le-ssl.conf
Congratulations! You have successfully enabled HTTPS on https://journal-lab.duckdns.org
```
Points clés :
- Certificat valide ~90 jours (durée standard Let's Encrypt), jusqu'au **22/03/2027**.
- Certificat et clé privée stockés dans `/etc/letsencrypt/live/journal-lab.duckdns.org/`.
- Un nouveau virtual host HTTPS créé automatiquement : `/etc/apache2/sites-available/ubuntu-websrv-le-ssl.conf` (port 443, certificat déjà configuré dedans).
- **Tâche de renouvellement automatique mise en place par certbot lui-même** (contrairement à DuckDNS, pas besoin de créer un cron à la main).

### Vérification de la redirection HTTP→HTTPS

```
curl -I http://journal-lab.duckdns.org
```
Résultat obtenu :
```
HTTP/1.1 301 Moved Permanently
Location: https://journal-lab.duckdns.org/
```
Confirme que certbot a configuré automatiquement la redirection de tout trafic HTTP vers HTTPS (comportement par défaut des versions récentes de certbot, sans action manuelle nécessaire).

### Vérification du certificat en navigateur

Accès à `https://journal-lab.duckdns.org`, clic sur le cadenas puis "Détails du certificat" : connexion confirmée sécurisée, certificat bien émis par **Let's Encrypt** (pas un certificat auto-signé).

### Observation : bruit de fond d'Internet dès l'ouverture des ports

Deux captures `tcpdump` parallèles (ports 80 et 443) lancées juste après l'ouverture des ports côté pare-feu/NAT montrent des tentatives de connexion venant d'IP et de noms d'hôtes inconnus (ex. `nsprotection.com`), quasiment immédiatement. C'est un phénomène normal et universel : toute IP publique avec un port ouvert se fait sonder en continu par des robots qui scannent l'ensemble de la plage IPv4 (pas une attaque ciblée). Le NAT/PAT utilisé ici limite l'exposition au strict minimum : seuls les ports 80/443 sont redirigés vers la VM, rien d'autre sur le PC hôte ou le reste du réseau domestique n'est atteignable — une exposition plus réduite qu'un réseau en mode Bridge, qui ferait de la VM un pair à part entière du réseau local.

**Phase 6 (certbot / Let's Encrypt) entièrement terminée.**

## Exercice 9 — HSTS (HTTP Strict Transport Security)

**Objectif :** empêcher qu'un attaquant en position réseau puisse intercepter la toute première requête HTTP avant sa redirection vers HTTPS, en demandant au navigateur de mémoriser que ce site doit toujours être contacté en HTTPS.

### Activation du module Apache

```
sudo a2enmod headers
```
Active le module Apache qui permet d'ajouter des en-têtes HTTP personnalisés à la réponse (nécessaire pour envoyer l'en-tête `Strict-Transport-Security`).

### Ajout de la directive HSTS

Dans le virtual host HTTPS créé par certbot :
```
sudo nano /etc/apache2/sites-available/ubuntu-websrv-le-ssl.conf
```
Ligne ajoutée à l'intérieur du bloc `<VirtualHost *:443>` :
```apache
Header always set Strict-Transport-Security "max-age=31536000; includeSubDomains"
```
- `max-age=31536000` : durée en secondes pendant laquelle le navigateur retient la consigne (31 536 000 s = 1 an, valeur standard recommandée).
- `includeSubDomains` : applique la même règle à d'éventuels sous-domaines.

**Petite erreur de frappe repérée et corrigée :** un `0` de trop avait été tapé initialement (`315360000` au lieu de `31536000`), donnant une durée d'environ 10 ans au lieu d'1 an. Repéré en comparant la sortie `curl` au contenu attendu, corrigé dans le fichier avant de poursuivre — bon réflexe de toujours vérifier la valeur réellement envoyée plutôt que de supposer que ce qui a été tapé est correct.

Application des changements :
```
sudo systemctl restart apache2
```

### Vérification

```
curl -I https://journal-lab.duckdns.org
```
Résultat obtenu (extrait) :
```
HTTP/1.1 200 OK
Strict-Transport-Security: max-age=31536000; includeSubDomains
```
En-tête HSTS bien présent et avec la valeur attendue.

**Phase 7 (HSTS) terminée.**

## Exercice 10 — Simulation du renouvellement automatique

**Objectif :** vérifier que la tâche de renouvellement mise en place automatiquement par certbot (Exercice 8) fonctionnera réellement le moment venu, sans attendre l'échéance réelle (~90 jours) ni risquer de modifier le certificat en place.

```
sudo certbot renew --dry-run
```
`--dry-run` simule l'intégralité du processus de renouvellement (y compris un nouveau challenge de validation auprès de Let's Encrypt) sans jamais remplacer le certificat réel ni consommer de quota auprès de Let's Encrypt.

Résultat obtenu :
```
Processing /etc/letsencrypt/renewal/journal-lab.duckdns.org.conf
Account registered.
Simulating renewal of an existing certificate for journal-lab.duckdns.org

Congratulations, all simulated renewals succeeded:
  /etc/letsencrypt/live/journal-lab.duckdns.org/fullchain.pem (success)
```
Confirme que le renouvellement automatique fonctionnera sans intervention manuelle à l'échéance du certificat.

**Phase 8 (renouvellement automatique) terminée.**

## Exercice 11 — Vérification finale globale

**Objectif :** valider en un seul passage l'ensemble de la chaîne mise en place (certificat, HTTPS, HSTS), pour conclure le labo.

```
curl -v https://journal-lab.duckdns.org 2>&1 | grep -E "SSL certificate|subject:|HTTP/|Strict-Transport|Location"
```
`-v` affiche le détail complet de l'échange (y compris la négociation TLS), filtré ensuite avec `grep` pour ne garder que les lignes utiles à la vérification.

![Vérification finale : certificat valide, HTTP/2, 200 OK, en-tête HSTS présent](img/09-verification-finale-globale.png)
> Résultat obtenu : `subject: CN=journal-lab.duckdns.org` (certificat émis pour le bon domaine), `SSL certificate verified via OpenSSL` (chaîne de confiance validée), `HTTP/1.1 200 OK` (serveur fonctionnel), et `Strict-Transport-Security: max-age=31536000; includeSubDomains` (HSTS actif). Les quatre éléments clés du labo confirmés en un seul passage.

**Phase 9 (vérification finale) terminée.**

## Exercice 12 — Test de sécurité : listing de répertoire

**Objectif :** vérifier qu'un visiteur ne peut pas accéder à des fichiers qu'il ne devrait pas voir, en testant soi-même le comportement du serveur plutôt que de le supposer.

### Reproduction du cas

```
sudo mkdir /var/www/ubuntu-websrv/html/test
sudo touch /var/www/ubuntu-websrv/html/test/secret.txt
```
Visite de `https://journal-lab.duckdns.org/test/` (le dossier, sans nom de fichier) : Apache a renvoyé une **liste cliquable du contenu du dossier** (`Index of /test`, avec `secret.txt` dedans), au lieu de refuser l'accès.

**Cause :** Ubuntu active par défaut l'option `Options Indexes` pour tout ce qui se trouve sous `/var/www/` (bloc `<Directory /var/www/>` dans `/etc/apache2/apache2.conf`). N'importe quel dossier sans page d'accueil (`index.html`) expose donc son contenu à quiconque devine ou tombe sur son adresse.

### Correction

Ajout d'un bloc `<Directory>` désactivant spécifiquement cette option, **dans les deux vhosts** (point important, détaillé ci-dessous) :
```apache
<Directory /var/www/ubuntu-websrv/html>
    Options -Indexes
</Directory>
```
Le `-` retire uniquement `Indexes`, sans toucher aux autres options héritées (`FollowSymLinks` reste actif).

**Piège rencontré :** la première correction, ajoutée uniquement dans `ubuntu-websrv.conf` (vhost du port 80), n'a eu aucun effet observable en navigateur. Raison : un bloc `<Directory>` imbriqué dans un `<VirtualHost>` ne s'applique **qu'à ce vhost précis**, pas globalement. Or le trafic testé passait par `https://` (port 443), géré par un fichier entièrement séparé créé par certbot (`ubuntu-websrv-le-ssl.conf`), qui ne contenait pas encore le correctif. Ajouté également dans ce second fichier, puis :
```
sudo systemctl reload apache2
```
Retest de `https://journal-lab.duckdns.org/test/` : `403 Forbidden`, comportement attendu.

**Nuance à retenir :** cette correction empêche de **découvrir** des fichiers en listant un dossier, mais pas d'y accéder **directement** si leur nom exact est déjà connu (`https://.../test/secret.txt` resterait joignable). La vraie protection d'un fichier sensible est de ne jamais le placer dans le document root public — `Options -Indexes` est une couche de défense supplémentaire, pas une solution à elle seule.

### Nettoyage

```
sudo rm -r /var/www/ubuntu-websrv/html/test
```

**Phase 10 (audit de sécurité basique) terminée. Labo HTTP/HTTPS entièrement terminé :** virtual host Apache, nom de domaine DDNS, redirection de port (VirtualBox NAT + Livebox NAT/PAT), pare-feu configuré, certificat HTTPS réel (Let's Encrypt), redirection HTTP→HTTPS automatique, HSTS actif, renouvellement automatique vérifié, listing de répertoire désactivé sur les deux vhosts.
