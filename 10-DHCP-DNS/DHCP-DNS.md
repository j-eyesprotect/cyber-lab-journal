[DHCP-DNS-Labo.md](https://github.com/user-attachments/files/36255553/DHCP-DNS-Labo.md)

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

## Exercice 3 — Capture DORA avec tcpdump (en cours, démarré le 11/12/2026)

**Objectif (chapitre 7) :** capturer les 4 paquets DORA (Discover/Offer/Request/Ack) pendant une négociation DHCP, comparer l'affichage avec/sans `-n`.

**Fait ce soir :**
- Capture lancée en simultané sur Ubuntu-DC et Ubuntu-Client : `sudo tcpdump -i enp0s3 port 67 or port 68`
- Pour forcer une nouvelle négociation sur un client déjà sous NetworkManager (pas de `dhclient`, donc le `dhclient -r`/`dhclient` du chapitre 11 ne s'applique pas) : `sudo nmcli connection down netplan-enp0s3` puis `sudo nmcli connection up netplan-enp0s3`
- Résultat obtenu : seulement **2 paquets** capturés (1 Request, 1 Reply) au lieu des 4 attendus pour un DORA complet — vus à l'identique des deux côtés (même segment réseau, confirmé).
- Un premier essai en `-v`/`-vv` a été fait pour décoder le type de message DHCP précis, mais pas encore interprété.

**Point ouvert à reprendre :** pourquoi seulement 2 paquets et pas 4 ? Piste à explorer : `nmcli connection down/up` ne fait peut-être qu'un renouvellement auprès d'un serveur déjà connu (le client se souvient de son bail précédent), plutôt qu'une vraie redécouverte DORA depuis zéro (chapitre 7 : DORA = négociation d'un client *sans aucune IP*, qui ne connaît encore aucun serveur). À tester la prochaine fois : relancer la capture avec `-v`/`-vv` pour lire le type exact de message DHCP, et/ou provoquer une vraie remise à zéro (ex: redémarrage complet de la VM client) pour voir si les 4 paquets DORA apparaissent cette fois.

[[04 - DHCP-DNS|← Cours DHCP/DNS]] · [[Idees-Exercices-Labo]]
