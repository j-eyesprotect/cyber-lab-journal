# Exercice 3 : le site est bloqué

Date : 24/12/2026. Machine : Ubuntu-websrv. Panne créée par `panne-websrv.sh`, sans connaître la cause.

**Ticket** : les visiteurs signalent que le site `https://journal-lab.duckdns.org` ne fonctionne plus.

**Symptôme constaté** : le site n'est plus accessible.

## Déroulé

J'ai vérifié les étages dans l'ordre : interface, adresse, route et connectivité (`ping`), puis le service. Apache était actif et je n'y ai vu aucune erreur. J'ai alors soupçonné le pare-feu.

```
sudo ufw status verbose
```

Le pare-feu est actif et bloque par défaut ce qui entre. Il n'y a plus aucune règle pour les ports 80 et 443.

![Pare-feu sans les ports 80 et 443](img/exercice-03-ufw-avant.png)

## Cause

Les règles qui autorisaient le site (ports 80 et 443) avaient été supprimées.

## Résolution

```
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw status verbose
```

![Ports 80 et 443 de nouveau autorisés](img/exercice-03-ufw-apres.png)

## Vérification

Le site s'affiche de nouveau dans mon navigateur, et depuis le serveur :

```
curl -I https://journal-lab.duckdns.org
```

![Réponse 200 OK en HTTPS](img/exercice-03-curl-200.png)

Vérifié aussi depuis le téléphone en 4G, Wi-Fi coupé : le site s'affiche.

## Ce que ça m'a appris

- Un service actif et sans erreur peut rester injoignable à cause du pare-feu.
- La réponse `HTTP/1.1 200 OK` est normale en HTTPS : HTTPS, c'est du HTTP dans un tunnel chiffré.
