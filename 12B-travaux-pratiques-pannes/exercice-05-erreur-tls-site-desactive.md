# Exercice 5 : erreur TLS, le site HTTPS n'est plus activé

Date : 25/12/2026. Machine : Ubuntu-websrv. Panne créée par `panne-websrv.sh`. Je connaissais son numéro (le seul pas encore tiré), pas son contenu.

**Ticket** : les visiteurs signalent que le site `https://journal-lab.duckdns.org` ne fonctionne plus.

**Symptôme constaté** : la connexion HTTPS échoue.

## Déroulé

### 1. Le message d'erreur

Depuis le serveur :

```bash
curl -I https://journal-lab.duckdns.org
```

![curl : wrong version number](img/exercice-05-curl-erreur.png)

Depuis Windows, la même panne donne un autre message :

```powershell
curl.exe -I https://journal-lab.duckdns.org
```

![curl.exe : SEC_E_INVALID_TOKEN](img/exercice-05-windows-erreur.png)

`curl` attend une réponse chiffrée (TLS) et reçoit autre chose.

### 2. Les étages

J'ai vérifié les étages : tout est bon jusqu'au service. Le problème est donc à l'étage 5.

### 3. Comparer les sites écrits et les sites activés

```bash
ls -l /etc/apache2/sites-available/
ls -l /etc/apache2/sites-enabled/
```

![Le fichier le-ssl est dans sites-available mais pas dans sites-enabled](img/exercice-05-sites.png)

| Fichier | Sert à | `sites-available` | `sites-enabled` |
|---|---|---|---|
| `ubuntu-websrv.conf` | HTTP, port 80 | oui | oui |
| `ubuntu-websrv-le-ssl.conf` | HTTPS, port 443 | oui | **non** |

## Cause

Le site HTTPS avait été désactivé. Apache écoutait toujours sur le port 443, mais sans la configuration qui lui dit de chiffrer : il répondait en clair.

## Résolution

```bash
sudo a2ensite ubuntu-websrv-le-ssl.conf
sudo systemctl reload apache2
```

`a2ensite` recrée dans `sites-enabled` un raccourci (la flèche `->`) vers le fichier de `sites-available`. Le `reload` fait relire la configuration.

## Vérification

```bash
curl -I https://journal-lab.duckdns.org
```

Résultat obtenu : `HTTP/1.1 200 OK`. La commande `sudo bash panne-websrv.sh reparer` confirme ensuite qu'il s'agissait de la panne n°2.

![Réponse 200 OK et confirmation de la panne n°2](img/exercice-05-repare.png)

## Ce que ça m'a appris

- `sites-available` contient les configurations écrites, `sites-enabled` celles qu'Apache utilise.
- Un fichier de configuration correct mais non activé est ignoré.
- Une erreur TLS peut venir d'un serveur qui répond sans chiffrer, pas forcément du certificat.
