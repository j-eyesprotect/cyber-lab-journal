[DHCP-DNS-Labo.md](https://github.com/user-attachments/files/36256490/DHCP-DNS-Labo.md)
---
title: DHCP/DNS — Labo pratique (CYBER-LAB)
aliases: [DHCP DNS Labo, Labo DHCP, journal DHCP labo]
---
# DHCP/DNS — Labo pratique (CYBER-LAB)

Journal de mise en pratique réelle (VirtualBox, labo CYBER-LAB) du cours [[04 - DHCP-DNS|DHCP/DNS]], exercice par exercice. Liste de départ : [[Idees-Exercices-Labo]].

## Topologie de référence (avant la série d'exercices)

| VM | IP | Statique/DHCP | Rôle |
|---|---|---|---|
| Ubuntu-DC | 192.168.10.10 (+ 192.168.56.10 admin) | Statique (Netplan) | Samba, intégration AD, backups |
| Ubuntu-01 | 192.168.10.20 | Statique | Logs centralisés (rsyslog) |
| Ubuntu-Client | 192.168.10.30 | Statique → passera en DHCP (Exercice 2) | Poste Linux |
| WIN-AD-DC01 | 192.168.10.50 | Statique | AD DC + DNS (`cyberlab.local`) |
| Win-Client | 192.168.10.40 | Statique → passera en DHCP (Exercice 4+) | Poste Windows, joint au domaine |

Réseau `192.168.10.0/24` totalement isolé, sans aucun routeur — pas de passerelle à distribuer en DHCP.

## Exercice 1 — Serveur DHCP sur Ubuntu-DC (11/12/2026)

**Objectif (chapitres 6 et 8) :** installer `isc-dhcp-server`, étendue `192.168.10.0/24`, pool restreint, exclusions des IP statiques, options DNS.

**Décisions prises :**
- Pool : `192.168.10.100` → `192.168.10.200` (laisse `.1`-`.99` disponible pour du statique).
- IP statiques à garder hors pool : `.10` (Ubuntu-DC), `.20` (Ubuntu-01), `.50` (WIN-AD-DC01) — naturellement hors `range` puisque toutes < `.100`.
- Pas d'`option routers` : aucun routeur n'existe dans ce réseau isolé ; une passerelle ne sert qu'au trafic *sortant* du `/24`, donc son absence ne casse ni le DHCP ni le DNS ici (toutes les machines se parlent en direct sur le même sous-réseau).
- `option domain-name-servers 192.168.10.50;` (WIN-AD-DC01, déjà autoritaire pour `cyberlab.local`).
- Écoute restreinte à `enp0s3` (réseau de production) via `/etc/default/isc-dhcp-server` (`INTERFACESv4="enp0s3"`), pour ne jamais répondre sur `enp0s8` (canal admin SSH `192.168.56.x`).

**Point retenu :** `isc-dhcp-server` n'a pas de mot-clé dédié "exclude" comme Windows DHCP — la protection vient uniquement du fait de garder les IP statiques hors du `range` configuré (+ commentaire de documentation dans le fichier). Windows DHCP (WIN-AD-DC01, Exercice 4) propose lui une vraie fonctionnalité d'exclusion dédiée — à comparer concrètement à ce moment-là.

**Configuration appliquée (`/etc/dhcp/dhcpd.conf`) :**
```
default-lease-time 600;
max-lease-time 7200;

subnet 192.168.10.0 netmask 255.255.255.0 {
  range 192.168.10.100 192.168.10.200;
  option domain-name-servers 192.168.10.50;
  option domain-name "cyberlab.local";
}
```

**Vérification :** `systemctl status isc-dhcp-server` → actif, log confirmant `Listening on LPF/enp0s3/.../192.168.10.0/24` et `Sending on LPF/enp0s3/...` — aucune ligne équivalente pour `enp0s8`, confirmant la restriction d'interface.

**Synthèse validée :** une future VM statique dans la plage basse (ex: Ubuntu-02 en `.15`) ne risque aucun conflit tant qu'elle reste hors du `range .100-.200`.

## Exercice 2 — Client Ubuntu-Client en DHCP (11/12/2026)

**Objectif :** repasser Ubuntu-Client (`enp0s3`) en DHCP via Netplan, vérifier le bail obtenu.

**Modification Netplan** (`renderer: NetworkManager`) :
```yaml
ethernets:
  enp0s3:
    dhcp4: true
```
Le bloc `addresses:` (ancienne IP statique `192.168.10.30/24`) est entièrement retiré — contradictoire avec `dhcp4: true`.

**Appliquer la config :** `sudo netplan apply` — sans cette commande, le fichier `.yaml` modifié reste lettre morte, l'interface garde son ancienne config tant qu'on ne l'applique pas (ou qu'on ne redémarre pas la machine).

**Vérification `ip a`** : `enp0s3` obtient `192.168.10.100/24`, flag `dynamic` présent, `valid_lft 596sec` — première IP du pool, bail actif.

**Vérification du bail (commande adaptée au renderer NetworkManager)** : `nmcli device show enp0s3` →
- `IP4.GATEWAY: --` (vide — confirme qu'aucune passerelle n'est distribuée, cohérent avec l'absence de routeur)
- `IP4.DNS[1]: 192.168.10.50` et `IP4.DOMAIN[1]: cyberlab.local` (les options `domain-name-servers`/`domain-name` définies côté serveur, bien reçues par le client)

Ces trois champs confirment un bail fonctionnel de bout en bout, pas qu'une IP tombée par hasard dans la bonne plage.

**À faire plus tard :** basculer aussi Win-Client en DHCP (même logique, côté Windows) — pas fait ce soir, prévu avec/après l'Exercice 4.

## Exercice 3 — Capture DORA avec tcpdump (11-12/12/2026)

**Objectif (chapitre 7) :** capturer les 4 paquets DORA (Discover/Offer/Request/Ack) pendant une négociation DHCP, comparer l'affichage avec/sans `-n`.

### Premier essai (11/12) : seulement 2 paquets, pas 4

Capture lancée avec `sudo tcpdump -i enp0s3 port 67 or port 68`, négociation forcée via `sudo nmcli connection down netplan-enp0s3` puis `up` — résultat : seulement **Request + Reply (ACK)**, jamais de Discover/Offer.

**Explication trouvée :** NetworkManager conserve sur disque la mémoire du dernier bail obtenu (fichier `/var/lib/NetworkManager/internal-<uuid>-enp0s3.lease`), même après un redémarrage complet de la VM. Tant que ce fichier existe, le client retente directement un `REQUEST` pour reprendre son ancienne IP plutôt qu'un vrai `DISCOVER` — un autre état légitime du protocole DHCP (reconduction de bail), mais pas le DORA complet du chapitre 7, qui ne concerne qu'un client sans aucune mémoire d'un bail antérieur.

### Deuxième essai (12/12) : DORA complet obtenu

Pour forcer une vraie redécouverte, le fichier de bail a été supprimé avant de relancer la connexion :
```
sudo nmcli connection down netplan-enp0s3
sudo rm /var/lib/NetworkManager/internal-1eef7e45-3b9d-3043-bee3-fc5925c90273-enp0s3.lease
sudo nmcli connection up netplan-enp0s3
```
Capture (`tcpdump -i enp0s3 -v port 67 or port 68`, sur Ubuntu-DC et Ubuntu-Client en simultané) → **4 paquets**, même `xid 0xc4db9db5` sur les 4, confirmant qu'ils appartiennent à la même négociation.

#### 1. DHCP Discover

![Paquet 1 - DHCP Discover](img/labo/01-discover.png)

#### 2. DHCP Offer

![Paquet 2 - DHCP Offer](img/labo/02-offer.png)

#### 3. DHCP Request

![Paquet 3 - DHCP Request](img/labo/03-request.png)

#### 4. DHCP Ack

![Paquet 4 - DHCP Ack](img/labo/04-ack.png)

### Comparaison avec/sans `-n` (testée le 12/12, après coup)

Capture refaite spécifiquement pour ce test, sur Ubuntu-DC, avec `sudo tcpdump -i enp0s3 -v -n port 67 or port 68` (négociation déclenchée par un simple `nmcli connection down`/`up` côté client, bail déjà connu donc 2 paquets Request/ACK suffisants pour comparer l'affichage). Deux différences concrètes par rapport à la capture sans `-n` :

1. **Les ports** : sans `-n`, `255.255.255.255.bootps` / `192.168.10.100.bootpc` (noms de service résolus) ; avec `-n`, `255.255.255.255.67` / `192.168.10.100.68` (numéros de port bruts). `-n` désactive donc aussi la résolution des noms de service, pas seulement celle des adresses IP.
2. **Le mystère `win-serv-ad` résolu** : avec `-n`, le champ `Domain-Name-Server` affiche directement `192.168.10.50` — le nom `win-serv-ad` vu dans la première capture (sans `-n`) a complètement disparu. Ça confirme que c'était bien une résolution de nom faite par tcpdump lui-même (via un mécanisme disponible sur Ubuntu-DC, probablement winbind du fait de son intégration AD — pas la zone reverse classique, qui n'existe toujours pas à ce stade). `-n` coupe cette résolution quelle que soit sa source.

### Ce qu'il faut retenir

- Le DORA à 4 messages (chapitre 7) ne s'observe que pour un client qui n'a **aucune mémoire** d'un bail antérieur — un cas plus rare en pratique qu'il n'y paraît.
- Un client qui a déjà eu une IP (même après reboot, même bail expiré) tente d'abord un `REQUEST` direct en 2 messages ; le DORA complet n'intervient que si ce `REQUEST` échoue ou si le client est vraiment vierge.
- Le `xid` (transaction ID) est le fil conducteur pour relier les 4 paquets d'une même négociation entre eux.
- `tcpdump -v` est nécessaire pour voir le type de message DHCP exact (`DHCP-Message (53)`) — sans `-v`, tout message client apparaît générique en "Request" BOOTP, tout message serveur en "Reply".
- `-n` désactive **toute** résolution de nom à l'affichage (IP *et* ports), peu importe le mécanisme derrière — vérifié concrètement : `bootps`/`bootpc` redeviennent `67`/`68`, et un nom résolu via winbind (`win-serv-ad`) redevient une IP brute.

[[04 - DHCP-DNS|← Cours DHCP/DNS]] · [[Idees-Exercices-Labo]] · [[dora-analyse|Pour comparer : même analyse en mode Packet Tracer/relais]]
