# Exercice 4 : le site répond « 403 Forbidden »

Date : 25/12/2026. Machine : Ubuntu-websrv. Panne créée par `panne-websrv.sh`, sans connaître la cause.

**Ticket** : les visiteurs signalent que le site `https://journal-lab.duckdns.org` ne fonctionne plus.

**Symptôme constaté** : le serveur répond, mais avec une erreur `403 Forbidden`.

## Déroulé

### 1. Ce que dit la 403

J'ai testé le pare-feu et Apache : rien d'anormal. Une `403` veut dire que la demande est bien arrivée jusqu'à Apache, et qu'Apache refuse de donner la page. La question n'est donc plus « le service tourne-t-il ? » mais **« pourquoi refuse-t-il ? »**.

### 2. Trouver le bon journal

Le journal général `error.log` ne contenait que des messages `notice` (arrêt et démarrage). Après avoir redemandé la page, j'ai classé les journaux du plus récemment modifié au plus ancien :

```bash
sudo ls -lt /var/log/apache2/
```

Le site a son propre journal d'erreurs : `ubuntu-websrv_error.log`.

![Liste des journaux, le journal d'erreurs du site est encadré](img/exercice-04-journaux.png)

### 3. Lire l'erreur

```bash
sudo tail -10 /var/log/apache2/ubuntu-websrv_error.log
```

Une ligne du journal, découpée en trois pour la lisibilité :

![Ligne d'erreur : core:error, Permission denied, chemin de index.html](img/exercice-04-log-permission.png)

| Morceau | Ce qu'il dit |
|---|---|
| `core:error` | c'est une vraie erreur |
| `(13)Permission denied` | accès refusé par le système |
| `file permissions deny server access` | les droits du fichier empêchent Apache de le lire |
| `/var/www/ubuntu-websrv/html/index.html` | le fichier concerné |

### 4. Vérifier les droits

```bash
sudo ls -l /var/www/ubuntu-websrv/html/
```

`index.html` est en `-rw-------` : seul `root` peut le lire. Les autres fichiers sont en `-rw-r--r--`. Un nom de dossier est masqué sur la capture.

![index.html en rw seul pour root](img/exercice-04-droits-avant.png)

## Cause

Les droits de la page d'accueil avaient été passés à `600`. Apache, qui n'est ni `root` ni du groupe `root`, ne pouvait plus la lire.

## Résolution

```bash
sudo chmod 644 /var/www/ubuntu-websrv/html/index.html
sudo ls -l /var/www/ubuntu-websrv/html/
```

| Chiffre | Pour qui | Droit |
|---|---|---|
| 6 | propriétaire | lire et écrire |
| 4 | groupe | lire |
| 4 | autres (dont Apache) | lire |

![Droits corrigés en 644](img/exercice-04-droits-apres.png)

Aucun `reload` nécessaire : les droits sont vérifiés à chaque demande.

## Vérification

```bash
curl -I https://journal-lab.duckdns.org
```

![Réponse 200 OK](img/exercice-04-curl-200.png)

## Ce que ça m'a appris

- Une `403` vient du serveur web lui-même : le réseau et le pare-feu ont laissé passer la demande.
- Un site peut avoir son propre journal, différent de `error.log`.
- `ls -lt` montre quel journal vient d'être écrit.
- Comparer les droits du fichier en cause avec ceux de ses voisins fait ressortir l'anomalie.
