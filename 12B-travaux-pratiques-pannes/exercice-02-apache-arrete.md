# Exercice 2 : le serveur web ne répond plus

Date : 23/12/2026. Machine : Ubuntu-websrv. Panne créée par `panne-websrv.sh`, sans connaître la cause.

**Ticket** : les visiteurs signalent que le site `https://journal-lab.duckdns.org` ne fonctionne plus.

**Symptôme constaté** : sur le téléphone, aucun accès au serveur.

## Déroulé

### 1. Interfaces et adresses

```
ip a
```

Les trois cartes sont `UP` avec la bonne adresse. Étages 1 et 2 bons.

### 2. Routes

```
ip route
```

La route par défaut passe par `10.0.4.2` (carte NAT) et les réseaux `192.168.10.0/24` et `192.168.56.0/24` sont présents. Étage 3 bon.

### 3. Pare-feu

```
sudo systemctl status ufw
sudo ufw status verbose
```

Pare-feu actif, ports 80 et 443 ouverts.

### 4. Connectivité

```
ping 192.168.10.10
ping -c 4 8.8.8.8
```

Ubuntu-DC et Internet répondent, sans perte. Étage 4 bon.

### 5. Service

```
sudo systemctl status apache2
```

Apache est `inactive (dead)` : voilà la cause.

![Apache arrêté : inactive (dead)](img/exercice-02-apache-inactif.png)

### 6. Réparation et vérification

Relance du service Apache, puis :

```
sudo systemctl status apache2
curl -kI https://localhost
```

Le service est `active (running)`, le site répond `200 OK`, et il s'affiche de nouveau sur le téléphone en 4G.

![Apache actif et réponse 200 OK](img/exercice-02-apache-relance.png)

## Ce que ça m'a appris

- Quand rien ne répond, `systemctl status` du service donne vite la réponse.
- La capture de la panne montre une ligne `ExecStop` réussie : Apache a été arrêté proprement, il n'a pas planté. Sur un vrai serveur, il reste à chercher qui l'a arrêté, et pourquoi.
