# Nginx en reverse proxy devant Apache

**Contexte :** serveur web auto-hébergé (`journal-lab.duckdns.org`) sur la VM Ubuntu `ubuntu-websrv`, derrière la box en NAT, avec Apache, un certificat Let's Encrypt et HSTS. Exercice bonus, hors programme officiel, commencé le 25/12/2026.

**Objectif :** placer Nginx devant Apache sur la même VM. Nginx reçoit les visiteurs sur les ports 80 et 443, Apache passe sur un port interne et Nginx lui relaie les requêtes.

## Architecture visée

```mermaid
flowchart LR
    Internet -->|80 et 443| Box[Box NAT]
    Box --> VBox[VirtualBox NAT]
    VBox --> Nginx[Nginx 80 et 443]
    Nginx -->|HTTP| Apache[Apache 127.0.0.1:8080]
```

## Étape 1 : instantané de la VM

Avant toute modification, instantané VirtualBox `AVANT-NGINX`, pris VM éteinte (menu **Machine → Prendre un instantané**).

Il permet de revenir à un serveur fonctionnel si la bascule se passe mal. Revenir en arrière efface aussi tout ce qui a changé depuis l'instantané.

- [x] Instantané `AVANT-NGINX` créé, VM redémarrée

## Étape 2 : état des lieux des ports en écoute

```bash
sudo ss -tlnp
```

| Option | Rôle |
|---|---|
| `-t` | connexions TCP uniquement |
| `-l` | ports en écoute uniquement |
| `-n` | numéros de ports au lieu des noms de services |
| `-p` | programme qui tient chaque port (nécessite `sudo`) |

Extrait du résultat (colonnes utiles) :

| Adresse et port | Programme | Rôle |
|---|---|---|
| `0.0.0.0:22` et `[::]:22` | `sshd` | administration SSH (IPv4 et IPv6) |
| `127.0.0.53:53` et `127.0.0.54:53` | `systemd-resolve` | résolveur DNS local, joignable uniquement depuis la VM |
| `*:80` | `apache2` | HTTP |
| `*:443` | `apache2` | HTTPS |

- [x] Apache occupe 80 et 443 : il faudra les libérer pour Nginx
- [x] Le port 8080 est libre

## Étape 3 : configuration Apache avant la bascule

```bash
cat /etc/apache2/ports.conf /etc/apache2/sites-enabled/*.conf
```

`cat` affiche le contenu des fichiers sans les modifier. `*.conf` désigne tous les fichiers du dossier qui se terminent par `.conf`, ici les deux sites actifs.

Ce que montre le résultat, et la destination prévue de chaque élément :

| Élément actuel | Emplacement | Après la bascule |
|---|---|---|
| `Listen 80` et `Listen 443` | `ports.conf` | Apache écoutera seulement sur `127.0.0.1:8080` |
| Redirection HTTP vers HTTPS | site port 80 | Nginx |
| Certificat et clé Let's Encrypt | site port 443 | Nginx |
| En-tête HSTS | site port 443 | Nginx |
| En-tête `Content-Security-Policy` | site port 443 | reste dans Apache |
| `Options -Indexes` (pas de listing) | les deux sites | reste dans Apache |
| Méthodes autorisées : `GET`, `POST`, `HEAD` | site port 443 | reste dans Apache |

- [x] Configuration relevée avant toute modification

## Étape 4 : bloquer Nginx avant son installation

Sur Ubuntu, un service fraîchement installé essaie de démarrer immédiatement. Nginx aurait voulu le port 80, déjà occupé par Apache.

```bash
sudo systemctl mask nginx
```

`mask` interdit tout démarrage du service, manuel ou automatique, jusqu'à un `unmask`. `disable` empêche seulement le démarrage au boot.

Résultat :

```
Created symlink '/etc/systemd/system/nginx.service' → '/dev/null'.
```

Le fichier du service pointe vers `/dev/null` (le vide) : systemd ne trouve rien à lancer.

- [x] Nginx bloqué avant installation, Apache continue de servir le site

## Étape 5 : installation de Nginx

```bash
sudo apt update && sudo apt install nginx
```

`apt update` rafraîchit la liste des paquets, `apt install` installe. `&&` ne lance la seconde commande que si la première a réussi.

Vérification :

```bash
nginx -v && sudo ss -tlnp
```

Résultat (extrait) :

```
nginx version: nginx/1.28.3 (Ubuntu)
LISTEN  *:80    users:(("apache2",...))
LISTEN  *:443   users:(("apache2",...))
```

- [x] Nginx 1.28.3 installé
- [x] Nginx n'écoute sur aucun port, Apache tient toujours 80 et 443

## Étape 6 : configuration Nginx, redirection HTTP vers HTTPS

La configuration est écrite pendant que Nginx est bloqué, donc sans effet sur le site.

```bash
sudo nano /etc/nginx/sites-available/ubuntu-websrv
```

```nginx
server {
    listen 80;
    listen [::]:80;
    server_name journal-lab.duckdns.org;
    return 301 https://journal-lab.duckdns.org$request_uri;
}
```

| Directive | Rôle |
|---|---|
| `server { }` | un site, équivalent du `<VirtualHost>` d'Apache |
| `listen 80` et `listen [::]:80` | port 80 en IPv4 et en IPv6 |
| `server_name` | nom de domaine concerné, équivalent de `ServerName` |
| `return 301` | redirection permanente vers l'adresse en `https` |
| `$request_uri` | chemin demandé par le visiteur, conservé tel quel |

Relu avec `cat`. Un fichier dans `sites-available` n'est pas actif tant qu'il n'est pas relié à `sites-enabled`.

- [x] Bloc de redirection écrit et relu

## Étape 7 : bloc HTTPS avec le certificat

Ajouté dans le même fichier, sous le bloc de redirection :

```nginx
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name journal-lab.duckdns.org;

    ssl_certificate /etc/letsencrypt/live/journal-lab.duckdns.org/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/journal-lab.duckdns.org/privkey.pem;
}
```

| Directive | Rôle |
|---|---|
| `listen 443 ssl` | port HTTPS avec chiffrement |
| `ssl_certificate` | certificat public du site |
| `ssl_certificate_key` | clé privée associée, gardée secrète sur le serveur |

Nginx lit les mêmes fichiers Let's Encrypt qu'Apache, sans copie ni nouveau certificat.

- [x] Bloc HTTPS écrit et relu

## Étape 8 : relais vers Apache

Ajouté dans le bloc HTTPS :

```nginx
    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
    }
```

| Directive | Rôle |
|---|---|
| `location /` | règle appliquée à toutes les adresses du site |
| `proxy_pass` | transmet la requête à Apache, sur le port 8080 de la VM |
| `proxy_set_header Host $host` | transmet à Apache le nom de domaine demandé par le visiteur |

`127.0.0.1` désigne la machine elle-même : ce port ne sera pas joignable depuis l'extérieur. Le trafic entre Nginx et Apache est en HTTP simple et ne sort pas de la VM.

- [x] Relais écrit et relu

## Étape 9 : transmettre l'adresse réelle du visiteur

Derrière un reverse proxy, Apache voit toutes les requêtes arriver de `127.0.0.1`. Les journaux deviendraient inutiles, et toute limitation basée sur l'adresse du visiteur serait partagée par tout le monde.

Ajouté dans `location /` :

```nginx
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_set_header X-Forwarded-Proto https;
```

| Directive | Rôle |
|---|---|
| `X-Forwarded-For $remote_addr` | transmet l'adresse réelle du visiteur, en écrasant toute valeur envoyée par le visiteur lui-même |
| `X-Forwarded-Proto https` | indique que le visiteur est venu en HTTPS |

Il reste à configurer Apache pour qu'il lise cet en-tête, et seulement quand il vient de Nginx.

- [x] En-têtes ajoutés côté Nginx et relus

## Étape 10 : en-têtes de sécurité côté Nginx

Ajouté dans le bloc HTTPS, au niveau de `server` :

```nginx
    add_header Strict-Transport-Security "max-age=31536000" always;
    server_tokens off;
```

| Directive | Rôle |
|---|---|
| `add_header Strict-Transport-Security` | HSTS : le navigateur n'utilise que HTTPS pendant un an |
| `always` | envoie l'en-tête aussi sur les pages d'erreur |
| `server_tokens off` | masque la version de Nginx |

Les autres en-têtes (CSP, `nosniff`, `Referrer-Policy`) restent gérés par Apache, Nginx les transmet.

**Fausses pistes rencontrées :**

- Les deux lignes avaient d'abord été placées à l'intérieur de `location /`. Nginx l'aurait accepté, mais elles n'auraient valu que pour ce `location`. Ce sont les accolades qui décident de l'appartenance, pas l'indentation.
- En les retapant, `server_tokens` est devenu `server_token` (un `s` oublié), détecté à l'étape 11.

## Étape 11 : activation du site et test de syntaxe

```bash
sudo ln -s /etc/nginx/sites-available/ubuntu-websrv /etc/nginx/sites-enabled/ && sudo nginx -t
```

`ln -s` crée un lien symbolique vers `sites-enabled` (équivalent de `a2ensite`). `nginx -t` vérifie la configuration sans démarrer Nginx.

Premier résultat :

```
[emerg] unknown directive "server_token" in /etc/nginx/sites-enabled/ubuntu-websrv:16
nginx: configuration file /etc/nginx/nginx.conf test failed
```

Le message donne le nom non reconnu, le fichier et le numéro de ligne (`:16`). Après correction avec `nano` :

```
nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
nginx: configuration file /etc/nginx/nginx.conf test is successful
```

- [x] Site activé et configuration validée

## Étape 12 : désactiver le site par défaut de Nginx

```bash
sudo rm /etc/nginx/sites-enabled/default && ls -l /etc/nginx/sites-enabled/
```

Seul le lien symbolique est supprimé, l'original reste dans `sites-available`. Sans cela, la page par défaut de Nginx répondrait aux visiteurs qui arrivent par l'adresse IP.

```
ubuntu-websrv -> /etc/nginx/sites-available/ubuntu-websrv
```

- [x] Seul le site `ubuntu-websrv` est actif

## Étape 13 : préparer le nouveau site Apache

Plutôt que de modifier les fichiers existants, on crée un nouveau site à partir d'une copie. Les originaux restent intacts pour revenir en arrière, et les protections sont reprises sans rien retaper.

```bash
sudo cp /etc/apache2/sites-available/ubuntu-websrv-le-ssl.conf /etc/apache2/sites-available/ubuntu-websrv-interne.conf && sudo nano /etc/apache2/sites-available/ubuntu-websrv-interne.conf
```

Dans la copie :

- suppression de l'enveloppe `<IfModule mod_ssl.c>`, des lignes de certificat et de l'en-tête HSTS, désormais gérés par Nginx ;
- `<VirtualHost *:443>` devient `<VirtualHost 127.0.0.1:8080>` : le site ne répond qu'aux demandes venant de la VM ;
- `ServerName journal-lab.duckdns.org` devient `ServerName https://journal-lab.duckdns.org` : les redirections produites par Apache pointent directement en `https`.

La CSP, l'absence de listing et la restriction des méthodes sont conservées.

- [x] Nouveau fichier préparé et relu (pas encore activé, site non coupé)

## Étape 14 : lire l'adresse réelle côté Apache

Ajouts dans le nouveau site `ubuntu-websrv-interne.conf` :

```apache
    RemoteIPHeader X-Forwarded-For
    RemoteIPInternalProxy 127.0.0.1
```

La ligne `CustomLog` est remplacée par :

```apache
    LogFormat "%a %l %u %t \"%r\" %>s %O \"%{Referer}i\" \"%{User-Agent}i\"" derriere_proxy
    CustomLog ${APACHE_LOG_DIR}/ubuntu-websrv_access.log derriere_proxy
```

| Directive | Rôle |
|---|---|
| `RemoteIPHeader` | en-tête dans lequel lire l'adresse du visiteur |
| `RemoteIPInternalProxy` | n'accorder sa confiance à cet en-tête que s'il vient de `127.0.0.1` (Nginx) |
| `%a` | adresse réelle du visiteur dans le journal, à la place de `%h` |

Module nécessaire :

```bash
sudo a2enmod remoteip
```

```
Module remoteip already enabled
```

- [x] Site interne complété, module `remoteip` activé

## Étape 15 : déplacer Apache sur le port 8080

```bash
sudo cp /etc/apache2/ports.conf ~/ports.conf.bak && sudo nano /etc/apache2/ports.conf
```

La ligne `Listen 80` et les deux blocs `<IfModule ...>` (qui contenaient `Listen 443`) sont remplacés par :

```apache
Listen 127.0.0.1:8080
```

Apache n'écoutera plus que les demandes venant de la VM : impossible de le joindre depuis Internet en contournant Nginx. Le changement ne prendra effet qu'au redémarrage d'Apache.

- [x] Sauvegarde `~/ports.conf.bak`, fichier modifié et relu (site non coupé)

## Étape 16 : changer de site actif et tester

```bash
sudo a2dissite ubuntu-websrv.conf ubuntu-websrv-le-ssl.conf && sudo a2ensite ubuntu-websrv-interne.conf && sudo apache2ctl configtest
```

`a2dissite` désactive les anciens sites (les fichiers restent dans `sites-available`), `a2ensite` active le nouveau, `configtest` vérifie la syntaxe sans redémarrer.

```
AH00558: apache2: Could not reliably determine the server's fully qualified domain name, using 127.0.1.1.
Syntax OK
```

`AH00558` est un avertissement, pas une erreur : aucun `ServerName` global n'est défini. Le site actif a le sien.

- [x] Nouveau site activé, syntaxe validée, Apache pas encore redémarré

## Étape 17 : la bascule

```bash
sudo systemctl restart apache2 && sudo systemctl unmask nginx && sudo systemctl enable --now nginx && sudo ss -tlnp
```

| Commande | Rôle |
|---|---|
| `restart apache2` | Apache redémarre sur 8080 et libère 80 et 443 |
| `unmask nginx` | lève le blocage de l'étape 4 |
| `enable --now nginx` | démarre Nginx immédiatement et à chaque démarrage de la VM |
| `ss -tlnp` | vérifie qui écoute sur quels ports |

Résultat (extrait) :

| Adresse et port | Programme |
|---|---|
| `0.0.0.0:80` et `[::]:80` | `nginx` |
| `0.0.0.0:443` et `[::]:443` | `nginx` |
| `127.0.0.1:8080` | `apache2` |

- [x] Nginx en façade, Apache uniquement en interne

## Étape 18 : test comme un vrai visiteur

Test depuis un téléphone, Wi-Fi coupé (trajet réel par Internet).

- [x] Le site fonctionne à travers Nginx

**Point relevé à ce test :** la page d'erreur 404 est toujours celle d'Apache (`Not Found`), alors que la façade est maintenant Nginx. Ce mélange laisse deviner qu'un Apache se trouve derrière.

## Étape 19 : observer la page 404 avant correction

```bash
curl -i --resolve journal-lab.duckdns.org:443:127.0.0.1 https://journal-lab.duckdns.org/nexistepas
```

`-i` affiche les en-têtes, `--resolve` joint Nginx directement sur la VM tout en gardant le vrai nom de domaine (certificat vérifié).

Résultat (extrait) :

```
HTTP/1.1 404 Not Found
Server: nginx
Content-Security-Policy: default-src 'self'; object-src 'none'; base-uri 'self'
Strict-Transport-Security: max-age=31536000

<h1>Not Found</h1>
<p>The requested URL was not found on this server.</p>
```

- [x] Constat confirmé : signature `nginx` dans les en-têtes, mais page d'erreur d'Apache

## Étape 20 : afficher la page 404 de Nginx

Ajouté dans le bloc HTTPS, au niveau de `server` :

```nginx
    proxy_intercept_errors on;
    error_page 404 @introuvable;

    location @introuvable {
        return 404;
    }
```

| Directive | Rôle |
|---|---|
| `proxy_intercept_errors on` | Nginx peut traiter lui-même les erreurs renvoyées par Apache |
| `error_page 404 @introuvable` | les 404 sont envoyées vers la règle nommée `introuvable` |
| `location @introuvable` | règle interne, qu'aucun visiteur ne peut appeler directement |
| `return 404` | répond avec la page 404 d'origine de Nginx |

```bash
sudo nginx -t && sudo systemctl reload nginx
```

`reload` applique la configuration sans couper le site, seulement si le test réussit.

Résultat avec le même `curl` qu'à l'étape 19 :

```
HTTP/1.1 404 Not Found
Server: nginx
Strict-Transport-Security: max-age=31536000

<center><h1>404 Not Found</h1></center>
<hr><center>nginx</center>
```

- [x] La page 404 est celle de Nginx, sans numéro de version (vérifié aussi dans le navigateur)

Effet constaté : sur cette page d'erreur, les en-têtes posés par Apache (`Referrer-Policy`, `X-Content-Type-Options`, `Content-Security-Policy`) ne sont plus envoyés, puisque la réponse d'Apache est remplacée. Le HSTS, posé par Nginx, reste.

## Étape 21 : vérifier les adresses dans le journal

```bash
sudo tail -n 5 /var/log/apache2/ubuntu-websrv_access.log
```

`tail -n 5` affiche les 5 dernières lignes d'un fichier.

Extrait (adresse masquée, requête abrégée) :

```
86.x.x.x - - [25/Dec/2026:16:15:14 +0000] "GET /... HTTP/1.0" 200 424 ...
```

- [x] Apache enregistre l'adresse publique du visiteur et non `127.0.0.1` : `X-Forwarded-For` et `mod_remoteip` fonctionnent

`HTTP/1.0` correspond ici à l'échange entre Nginx et Apache, version que Nginx 1.28 utilise par défaut vers le serveur de derrière.

## Étape 22 : vérifier la méthode de renouvellement du certificat

```bash
sudo cat /etc/letsencrypt/renewal/journal-lab.duckdns.org.conf
```

Extrait :

```
authenticator = apache
installer = apache
```

`authenticator` est la manière de prouver que le domaine nous appartient, `installer` le serveur que certbot configure ensuite. Les deux passent encore par Apache, qui n'est plus en façade : le renouvellement doit être adapté.

- [x] Méthode de renouvellement identifiée

## Étape 23 : essai à blanc avec la méthode `webroot`

Avec `webroot`, certbot dépose un fichier de preuve dans le dossier du site, que Let's Encrypt vient lire par Internet (Nginx, redirection HTTPS, puis Apache). Il n'a plus à modifier la configuration d'un serveur web.

```bash
sudo certbot certonly --cert-name journal-lab.duckdns.org --webroot -w /var/www/ubuntu-websrv/html -d journal-lab.duckdns.org --dry-run
```

`--dry-run` répète l'opération avec les serveurs de test, sans toucher au certificat en place.

```
The dry run was successful.
```

- [x] La preuve par `webroot` passe à travers Nginx et Apache

## Étape 24 : enregistrer la méthode `webroot`

```bash
sudo certbot reconfigure --cert-name journal-lab.duckdns.org --webroot -w /var/www/ubuntu-websrv/html --deploy-hook "systemctl reload nginx"
```

`reconfigure` modifie la fiche de renouvellement sans remplacer le certificat. `--deploy-hook` recharge Nginx après chaque vrai renouvellement, pour qu'il relise les nouveaux fichiers. Certbot a proposé d'exécuter ce rechargement pendant l'essai, réponse `R`.

Fiche après modification (extrait) :

```
authenticator = webroot
installer = apache
renew_hook = systemctl reload nginx
```

- [x] Preuve par `webroot` et rechargement de Nginx enregistrés
- [ ] La ligne `installer = apache` est restée, à traiter

## Étape 25 : retirer l'ancien réglage Apache du renouvellement

```bash
sudo cp /etc/letsencrypt/renewal/journal-lab.duckdns.org.conf ~/renouvellement.bak && sudo nano /etc/letsencrypt/renewal/journal-lab.duckdns.org.conf
```

Après une sauvegarde, la ligne `installer = apache` est supprimée. Essai à blanc avec la fiche modifiée :

```bash
sudo certbot renew --dry-run
```

```
Congratulations, all simulated renewals succeeded:
  /etc/letsencrypt/live/journal-lab.duckdns.org/fullchain.pem (success)
```

- [x] Renouvellement simulé avec succès, sans dépendre de la configuration Apache

## Étape 26 : observer la page 403

```bash
sudo grep installer /etc/letsencrypt/renewal/journal-lab.duckdns.org.conf; curl -i -X DELETE --resolve journal-lab.duckdns.org:443:127.0.0.1 https://journal-lab.duckdns.org/
```

`grep` n'affiche rien : la ligne `installer` est bien supprimée. `-X DELETE` utilise une méthode interdite, ce qui provoque un refus sans rien supprimer.

```
HTTP/1.1 403 Forbidden
Server: nginx

<h1>Forbidden</h1>
<p>You don't have permission to access this resource.</p>
```

- [x] Méthode interdite toujours refusée à travers Nginx
- [x] Constat : la page 403 affichée est encore celle d'Apache

## Étape 27 : afficher la page 403 de Nginx

Ajouté dans le bloc HTTPS :

```nginx
    error_page 403 @interdit;

    location @interdit {
        return 403;
    }
```

```bash
sudo nginx -t && sudo systemctl reload nginx && curl -i -X DELETE --resolve journal-lab.duckdns.org:443:127.0.0.1 https://journal-lab.duckdns.org/
```

**Fausse alerte rencontrée :** juste après le `reload`, le `curl` affichait encore la page d'Apache. La configuration était pourtant correcte (vérifiée avec `cat`), et la même requête relancée un peu plus tard donnait :

```
HTTP/1.1 403 Forbidden
Server: nginx

<center><h1>403 Forbidden</h1></center>
<hr><center>nginx</center>
```

Explication retenue : `reload` rend la main avant que les nouveaux processus de Nginx aient pris le relais. Une requête enchaînée immédiatement peut encore être servie avec l'ancienne configuration.

- [x] La page 403 est celle de Nginx

## Étape 28 : test du redémarrage

```bash
sudo reboot
```

Puis, après reconnexion :

```bash
sudo ss -tlnp
```

| Adresse et port | Programme |
|---|---|
| `0.0.0.0:80` et `[::]:80` | `nginx` |
| `0.0.0.0:443` et `[::]:443` | `nginx` |
| `127.0.0.1:8080` | `apache2` |

- [x] Tout repart seul après un redémarrage de la VM

## Étape 29 : conservation des journaux (26/12/2026)

Les journaux de Nginx sont découpés chaque jour par `logrotate`, réglage dans `/etc/logrotate.d/nginx`.

```bash
sudo nano /etc/logrotate.d/nginx
```

Une seule valeur modifiée : `rotate 14` devient `rotate 7` (essayé d'abord avec 28). `rotate` est le nombre d'anciennes copies gardées pour chaque journal : avec `daily`, 7 copies font environ une semaine, suffisant pour une machine d'entraînement. En entreprise, la durée se décide avec le responsable et dans le respect de la loi (une adresse IP est une donnée personnelle).

Test à blanc, qui ne modifie rien :

```bash
sudo logrotate -d /etc/logrotate.d/nginx
```

Résultat (extrait) :

```
rotating pattern: /var/log/nginx/*.log after 1 days empty log files are not rotated, (7 rotations), old logs are removed
```

- [x] 7 rotations prises en compte, aucune erreur

## Étape 30 : un journal au nom du site

Nginx écrivait dans `access.log` et `error.log`. Avec un deuxième site, tout serait mélangé. Les journaux portent donc le nom du **site** (et non celui de la machine).

```bash
sudo nano /etc/nginx/sites-available/ubuntu-websrv
```

Ajouté dans **les deux** blocs `server` :

```nginx
    access_log /var/log/nginx/journal-lab_access.log;
    error_log /var/log/nginx/journal-lab_error.log;
```

Test puis application :

```bash
sudo nginx -t
sudo systemctl reload nginx
```

**Fausses pistes rencontrées :**

- Un `:` après la directive, et le nom du fichier séparé du dossier par une espace.
- `nginx -t` répondait alors :

```
[emerg] unknown log format "journal-lab_access.log" in /etc/nginx/sites-enabled/ubuntu-websrv:5
```

Nginx découpe la ligne aux espaces : après `access_log`, le premier mot est le fichier, le second un nom de format. Il faut donc un seul chemin complet, terminé par `.log` pour que `logrotate` le prenne en compte.

- [x] Les deux nouveaux journaux existent et les visites s'y écrivent

## Étape 31 : droits des nouveaux journaux

```bash
sudo ls -l /var/log/nginx/
```

Les nouveaux fichiers appartenaient à `root:root` et étaient lisibles par tous les comptes (`-rw-r--r--`), alors qu'ils contiennent des adresses IP.

```bash
sudo chown www-data:adm /var/log/nginx/journal-lab_*.log
sudo chmod 640 /var/log/nginx/journal-lab_*.log
```

Résultat :

```
-rw-r----- 1 www-data adm ... journal-lab_access.log
-rw-r----- 1 www-data adm ... journal-lab_error.log
```

- [x] Mêmes propriétaire et droits que les journaux d'origine

## Configuration Nginx complète (26/12/2026)

Fichier `/etc/nginx/sites-available/ubuntu-websrv` :

```nginx
server {
    listen 80;
    listen [::]:80;
    server_name journal-lab.duckdns.org;
    access_log /var/log/nginx/journal-lab_access.log;
    error_log /var/log/nginx/journal-lab_error.log;
    return 301 https://journal-lab.duckdns.org$request_uri;
}

server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name journal-lab.duckdns.org;
    access_log /var/log/nginx/journal-lab_access.log;
    error_log /var/log/nginx/journal-lab_error.log;

    ssl_certificate /etc/letsencrypt/live/journal-lab.duckdns.org/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/journal-lab.duckdns.org/privkey.pem;
    add_header Strict-Transport-Security "max-age=31536000" always;
    server_tokens off;

    proxy_intercept_errors on;
    error_page 404 @introuvable;
    error_page 403 @interdit;
    location @introuvable {
        return 404;
    }
    location @interdit {
        return 403;
    }
    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_set_header X-Forwarded-Proto https;
    }
}
```

## Bilan

- Nginx est la façade : HTTPS, redirection, HSTS, pages d'erreur 403 et 404.
- Apache sert le contenu, joignable uniquement depuis la VM.
- Apache enregistre toujours l'adresse réelle des visiteurs.
- Le certificat se renouvelle par la méthode `webroot`, avec rechargement de Nginx (simulation réussie).
- Nginx écrit dans des journaux au nom du site, gardés 7 jours.
