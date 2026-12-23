# Exercice 1 : le site HTTPS ne fonctionne plus

Date : 23/12/2026. Machine : Ubuntu-websrv. Panne créée par `panne-websrv.sh`, sans connaître la cause.

**Ticket** : les visiteurs signalent que le site `https://journal-lab.duckdns.org` ne fonctionne plus.

## Diagnostic

| Étage | Vérification | Résultat |
|---|---|---|
| 1 et 2. Interface, adresse | `ip -br addr` | les trois cartes sont `UP` avec la bonne adresse |
| 3 et 4. Route, connectivité | `ping -c 4 8.8.8.8` | 4 réponses sur 4 |
| 5. Service | `sudo systemctl status apache2` | actif |
| 5. Port | `sudo ss -tlpn` | Apache écoute sur 80 et 443 |
| 5. Pare-feu | `sudo ufw status` | ports 80 et 443 autorisés |
| 5. Journaux | `sudo systemctl status apache2` | `Warning: DocumentRoot [/var/www/ubuntu-websrv/htm]` |

## Déroulé détaillé

### 1. Vérifier les cartes et les adresses

```
ip a
ip -br addr
```

Les trois cartes sont `UP` : `enp0s3` en `192.168.10.60` (réseau interne), `enp0s8` en `192.168.56.60` (host-only), `enp0s9` en `10.0.4.15` (NAT). Étages 1 et 2 bons.

### 2. Tester le site depuis le serveur lui-même

```
curl -I https://localhost
curl -I http://localhost
```

En HTTPS : erreur 60, le nom du certificat ne correspond pas à `localhost`. En HTTP : `200 OK`. Apache répond donc au moins en HTTP.

### 3. Vérifier le pare-feu

```
sudo ufw status
sudo systemctl status ufw
```

Pare-feu actif, ports 80 et 443 autorisés depuis partout, SSH limité aux réseaux du labo. Le pare-feu n'est pas en cause.

### 4. Vérifier le service Apache

```
sudo systemctl status apache2
```

Le service est `active (running)`. Je me suis arrêté à cet état, sans lire les messages en bas de l'écran. La réponse y était déjà.

### 5. Vérifier la connectivité

```
ping -c 4 8.8.8.8
```

4 réponses sur 4 : le serveur sort bien sur Internet.

### 6. Vérifier les ports en écoute

```
sudo ss -tlpn
```

J'ai d'abord cru qu'Apache n'écoutait pas sur 80 et 443. En relisant, les lignes `*:80` et `*:443` sont bien là : `*` signifie toutes les adresses de la machine.

### 7. Tester les ports, puis l'adresse

```
nc -zr 10.0.4.15 80
nc -zr 10.0.4.15 443
curl -I https://192.168.10.60
```

Les deux ports acceptent la connexion. Le `curl` en HTTPS échoue encore sur le certificat.

### 8. Fausse piste : certbot

```
sudo systemctl status certbot
```

Voyant `inactive (dead)`, j'ai pensé que le certificat n'était plus délivré. C'est l'état normal de ce service entre deux renouvellements.

### 9. Relire les journaux : l'erreur

En revenant sur `sudo systemctl status apache2`, la ligne `Warning` apparaît : Apache cherche le site dans `/var/www/ubuntu-websrv/htm`. Il manque le `l` de `html`.

![Sortie de systemctl status apache2 montrant le DocumentRoot en htm](img/exercice-01-warning-documentroot.png)

### 10. Trouver le bon fichier

```
ls -l /etc/apache2/sites-available/
```

Un premier essai avec `nano` a ouvert un fichier vide : ce n'était pas le bon nom. La liste montre deux fichiers pour le site. HTTP fonctionnait et pas HTTPS : le fichier à corriger est `ubuntu-websrv-le-ssl.conf`.

### 11. Réparer et vérifier

```
sudo nano /etc/apache2/sites-available/ubuntu-websrv-le-ssl.conf
sudo systemctl reload apache2
curl -kI https://localhost
```

Après ajout du `l`, le site restait inaccessible tant qu'Apache n'avait pas relu sa configuration. Après le `reload` : `HTTP/1.1 200 OK`. Le site s'affiche aussi sur le téléphone.

## Fausses pistes

- **Erreur de certificat** avec `curl -I https://localhost` ou `https://192.168.10.60` : normale, le certificat est au nom du site, pas à `localhost` ni à l'adresse IP.
- **`certbot.service` en `inactive (dead)`** : normal, il ne tourne que lorsque son minuteur le déclenche.

## Cause

Dans `/etc/apache2/sites-available/ubuntu-websrv-le-ssl.conf`, le `DocumentRoot` pointait vers `htm` au lieu de `html`. Seul le site HTTPS était touché : HTTP a son propre fichier (`ubuntu-websrv.conf`).

## Résolution

Correction de la ligne avec `sudo nano`, puis `sudo systemctl reload apache2`.

**Vérification** : `curl -kI https://localhost` répond `200 OK`.

## Ce que ça m'a appris

- Un service actif, un port en écoute et un pare-feu ouvert ne garantissent pas que le site s'affiche : il faut lire les journaux.
- Un fichier vide dans `nano` signale souvent un nom de fichier mal tapé.
