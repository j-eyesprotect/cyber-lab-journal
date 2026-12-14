[DHCP-DNS-Labo.md](https://github.com/user-attachments/files/36261739/DHCP-DNS-Labo.md)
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

## Exercice 4 — DHCP + DDNS sur WIN-AD-DC01 (12/12/2026)

**Objectif (chapitre 10) :** ajouter le rôle DHCP sur WIN-AD-DC01 (déjà serveur DNS/AD), activer la mise à jour dynamique DNS, vérifier qu'un client Windows obtient automatiquement son enregistrement `A` dans `cyberlab.local` sans intervention manuelle.

**Décision — cohabitation des deux serveurs DHCP sur le même `/24` :** plutôt que de désactiver `isc-dhcp-server` sur Ubuntu-DC, les deux serveurs restent actifs simultanément avec des pools strictement non chevauchants :
- Ubuntu-DC : `192.168.10.100` → `192.168.10.200` (inchangé depuis l'Exercice 1)
- WIN-AD-DC01 : `192.168.10.201` → `192.168.10.240`

Aucun conflit réel possible même si les deux serveurs répondent à la même requête broadcast : le client choisit une seule offre, et le serveur « perdant » n'agit pas puisque le `REQUEST` broadcasté nomme explicitement le Server-ID du serveur choisi.

**Installation du rôle DHCP :** Gestionnaire de serveur → Ajouter des rôles et fonctionnalités → rôle **DHCP**.

**Autorisation AD (obligatoire) :** un serveur DHCP non autorisé dans l'annuaire AD ignore silencieusement toutes les requêtes clientes — protection native contre les serveurs DHCP non autorisés (rogue). L'assistant de configuration post-installation (« Assistant Configuration post-installation DHCP ») a géré en une fois :
- la création des groupes de sécurité DHCP,
- l'autorisation du serveur dans AD, avec les identifiants `CYBERLAB\Administrateur`.

Les deux étapes confirmées « Terminé ». Le service DHCP a été redémarré ensuite (requis par l'assistant pour que les groupes de sécurité prennent effet).

**Création de l'étendue (`192.168.10.201-240`) :**
- Masque : `255.255.255.0`
- Exclusions : aucune — toutes les IP statiques du labo (`.10`, `.20`, `.40`, `.50`) sont `< .201`, donc déjà hors de cette plage.
- Passerelle (routeur) : laissée vide — cohérent avec l'absence de routeur dans ce réseau isolé (même logique qu'Exercice 1).
- Domaine/serveur DNS : auto-renseignés `cyberlab.local` / `192.168.10.50`.
- WINS : ignoré (non utilisé dans ce labo).
- Étendue activée immédiatement.

**Paramètres DNS de l'étendue (onglet DNS) — laissés aux valeurs par défaut Microsoft :**
- *Mettre à jour les enregistrements DNS uniquement si le client DHCP le demande* (plutôt que *Toujours mettre à jour*) : c'est le bon défaut pour des clients Windows modernes, qui demandent systématiquement la mise à jour eux-mêmes. Basculer sur *Toujours mettre à jour* ferait du serveur DHCP le propriétaire de l'enregistrement DNS à la place du client, au risque de conflits de permissions.
- *Ignorer les enregistrements PTR et A lorsque le bail est supprimé* (coché) : traduction française trompeuse — ça ne veut pas dire « ignorer » au sens de ne rien faire, mais bien nettoyer (supprimer) les enregistrements PTR/A obsolètes quand le bail expire. Comportement voulu, laissé coché.
- Compatibilité NT4.0 et désactivation des mises à jour PTR : laissées décochées (aucun client legacy dans ce labo).

**Vérification zone DNS (`cyberlab.local`, propriétés générales) :** mise à jour dynamique déjà réglée sur **Sécurisé uniquement** — cohérent avec une zone intégrée à l'AD et des clients joints au domaine (authentification Kerberos). Aucun changement nécessaire.

**Côté client (Win-Client) :** bascule de la carte réseau sur *Obtenir une adresse IP automatiquement* / *Obtenir les adresses des serveurs DNS automatiquement*. Résultat obtenu :
- IPv4 : `192.168.10.201` → bien dans la nouvelle étendue WIN-AD-DC01 (`.201-240`), pas dans celle d'Ubuntu-DC
- Serveur DNS : `192.168.10.50`
- Suffixe DNS : `cyberlab.local`

**Vérification DDNS (console DNS, WIN-AD-DC01 → zone `cyberlab.local`) :** un enregistrement **Hôte (A)** `DESKTOP-BD3407I` → `192.168.10.201` est apparu automatiquement, sans aucune action manuelle de création ou de modification dans la console DNS.

### Ce qu'il faut retenir

- La DDNS sert à garder les enregistrements DNS synchronisés automatiquement avec les IP distribuées dynamiquement par DHCP — sans elle, chaque changement d'IP côté client nécessiterait une mise à jour manuelle de la zone DNS.
- Contrairement à `isc-dhcp-server` (Exercice 1), Windows DHCP propose une vraie fonctionnalité d'exclusion dédiée dans l'assistant de création d'étendue — mais elle n'était pas nécessaire ici puisque toutes les IP statiques existantes étaient déjà hors de la plage choisie.
- Deux serveurs DHCP peuvent cohabiter sans conflit sur le même réseau tant que leurs pools ne se chevauchent jamais — pas besoin de choisir entre les désactiver l'un l'autre.
- Un serveur DHCP Windows doit être **autorisé dans l'AD** pour fonctionner ; sans autorisation, il reste silencieux et ignore toutes les requêtes clientes (protection anti-rogue DHCP).
- Le réglage « uniquement si le client le demande » reste le bon choix par défaut avec des clients Windows modernes — c'est le client, pas le serveur DHCP, qui doit rester propriétaire de son enregistrement DNS.

## Exercice 5 — Zone de recherche inversée sur WIN-AD-DC01 (14/12/2026)

**Objectif (chapitre 5) :** créer une zone de recherche inversée pour `192.168.10.0/24` sur WIN-AD-DC01, puis vérifier avec `nslookup`/`dig -x` qu'une IP de client DHCP renvoie bien son nom.

**Rappel conceptuel — pourquoi les octets sont inversés :** le DNS délègue toujours de la racine vers le détail, de droite à gauche (`www.cyberlab.local` : `local` → `cyberlab` → `www`, du plus général au plus spécifique). Une IP est organisée dans l'autre sens : le premier octet est le plus général (bloc d'allocation large), le dernier le plus spécifique (l'hôte). Pour que la délégation DNS fonctionne correctement sur une IP, il faut donc inverser l'ordre des octets — d'où le suffixe `.in-addr.arpa` et le nom de zone `10.168.192.in-addr.arpa` pour `192.168.10.0/24`.

**Création de la zone (assistant « Nouvelle zone » → Zones de recherche inversée) :**

#### 1. Type de zone

![Type de zone](img/labo/05-reverse-type-zone.png)

Zone principale + enregistrement dans Active Directory, même logique que `cyberlab.local`.

#### 2. ID réseau

![ID réseau](img/labo/06-reverse-id-reseau.png)

L'ID réseau est saisi dans l'ordre normal (`192.168.10`) ; l'assistant calcule et affiche lui-même le nom de zone déjà inversé (`10.168.192.in-addr.arpa`) — aucune inversion manuelle à faire.

#### 3. Mise à jour dynamique

![Mise à jour dynamique](img/labo/07-reverse-maj-dynamique.png)

Mises à jour dynamiques sécurisées uniquement, cohérent avec la zone directe.

**Premier test — IP non concernée (`.101`, piège identifié en cours de route) :** en testant la résolution inverse d'une IP de Win-Client obtenue juste avant (`192.168.10.101`), aucun enregistrement PTR trouvé (`NXDOMAIN`). **Explication :** les deux serveurs DHCP cohabitant sur le même réseau (Exercice 4) peuvent tous les deux répondre à un `DISCOVER` broadcast — le client accepte la première offre valide, pas forcément celle du serveur visé. Ici, c'est Ubuntu-DC qui a répondu en premier, attribuant `.101` (pool `.100-.200`). Or `isc-dhcp-server` n'a jamais été configuré avec de la DDNS (aucun `ddns-update-style` dans sa config) : aucune mise à jour DNS n'est déclenchée, ni en direct ni en inverse, quand c'est lui qui distribue l'IP.

**Correction :** le service `isc-dhcp-server` a été arrêté temporairement sur Ubuntu-DC, puis un `ipconfig /release` + `ipconfig /renew` a été refait sur Win-Client — cette fois le bail vient bien de WIN-AD-DC01, IP `192.168.10.201`.

**Vérification finale :**

#### 4. `dig -x` depuis Ubuntu-DC

![Test dig -x](img/labo/08-reverse-dig-test.png)

`status: NOERROR`, réponse `201.10.168.192.in-addr.arpa → DESKTOP-BD3407I.cyberlab.local`.

#### 5. `nslookup` depuis Win-Client

![Test nslookup](img/labo/09-reverse-nslookup-test.png)

Le message « DNS request timed out... Address: ::1 » qui apparaît en premier est juste `nslookup` qui échoue à résoudre le nom de son propre serveur pour l'affichage — du bruit cosmétique sans rapport avec la requête. La vraie réponse, juste en dessous, est correcte : `192.168.10.201 → DESKTOP-BD3407I.cyberlab.local`.

### Ce qu'il faut retenir

- Les octets d'une IP sont inversés dans une zone de recherche inversée parce que le DNS délègue toujours du général vers le spécifique, de droite à gauche — et l'ordre « général → spécifique » d'une IP est inverse de celui d'un nom de domaine.
- Faire cohabiter deux serveurs DHCP sur le même réseau (Exercice 4) a une vraie conséquence pratique : on ne maîtrise pas quel serveur répond à un client donné, négociation par négociation — même sans conflit d'IP.
- Seul le serveur DHCP configuré avec de la DDNS (ici WIN-AD-DC01) met à jour les zones DNS ; un serveur DHCP sans DDNS (ici `isc-dhcp-server`) distribue des IP valides mais ne laisse aucune trace dans le DNS, direct ou inverse.
- Avec `nslookup`, un message de type « DNS request timed out » en tête de résultat ne signifie pas forcément que la requête a échoué : il peut s'agir d'une résolution annexe (le nom du serveur interrogé) séparée de la vraie réponse, qui suit juste en dessous.


## Exercice 6 — Dépannage volontaire : panne DHCP (14/12/2026)

**Objectif :** couper le(s) service(s) DHCP, observer le comportement d'un client qui ne peut plus renouveler son bail, puis relancer le service et vérifier le retour à la normale.

**Point de méthode :** avec deux serveurs DHCP qui cohabitent sur le même réseau (Exercice 4), couper un seul des deux ne suffit pas pour observer une vraie panne — l'autre peut répondre à sa place. Il faut donc couper **les deux** en même temps :
- Ubuntu-DC : `sudo systemctl stop isc-dhcp-server`
- WIN-AD-DC01 : service **Serveur DHCP** arrêté depuis `services.msc` (à ne pas confondre avec **Client DHCP**, un service système protégé présent sur toutes les machines Windows, sans rapport avec le rôle serveur).

**Incident annexe rencontré en cours de route (avant le vrai test) :** en coupant uniquement Ubuntu-DC, un `ipconfig /release` sur Win-Client (qui était encore en `.101`, attribué par erreur par Ubuntu-DC avant l'Exercice 5) a fait basculer la machine en adresse **APIPA** (`169.254.214.178`), alors que WIN-AD-DC01 était pourtant toujours actif. Explication la plus probable : après un `/release`, Windows retente une acquisition avec un délai très court avant de basculer en APIPA par sécurité ; un `/renew` manuel juste après, avec un timing normal, a bien abouti sur `192.168.10.201` auprès de WIN-AD-DC01.

## Exercice 7 — PTR manuel pour une machine statique (Ubuntu-01, 14/12/2026)

**Objectif (chapitre 5, idée notée plus tôt) :** créer manuellement un enregistrement PTR pour Ubuntu-01 (`192.168.10.20`, IP statique) dans la zone inversée, et comprendre pourquoi une machine statique n'obtient jamais ce PTR toute seule.

**Pourquoi c'est nécessaire :** contrairement aux clients DHCP (Win-Client, Ubuntu-Client), une machine en IP statique ne passe jamais par le mécanisme de DDNS vu aux Exercices 4 et 5 — personne ne déclenche jamais de mise à jour DNS pour elle. Sans intervention manuelle, elle reste donc invisible en résolution inverse, même si la zone existe. Vérifié avant modification : `nslookup ubuntu-01.cyberlab.local` → `NXDOMAIN` (aucun enregistrement A non plus).

**Création (A + PTR en une seule opération) :** dans la console DNS, zone directe `cyberlab.local` → **Nouvel hôte (A ou AAAA)** → nom `ubuntu-01`, IP `192.168.10.20`, case **« Créer un enregistrement de pointeur (PTR) associé »** cochée.

![Enregistrement A créé](img/labo/12-ptr-a-record.png)

Cette case évite de dupliquer le travail dans les deux zones séparément : comme la zone inversée existe déjà (Exercice 5), Windows crée le PTR correspondant automatiquement, dans la foulée du A.

**Incident de vérification — un faux problème :** `dig -x 192.168.10.20` depuis Ubuntu-DC a d'abord renvoyé un PTR incomplet, juste `ubuntu-01.` sans le domaine, alors que `nslookup` depuis Windows affichait bien le nom complet. Vérification directe dans les propriétés du PTR sur WIN-AD-DC01 :

![Propriétés du PTR](img/labo/13-ptr-properties.png)

L'enregistrement est bien formé (`ubuntu-01.cyberlab.local.`, complet). Le problème venait donc d'ailleurs. En interrogeant directement le serveur autoritaire plutôt que le résolveur local d'Ubuntu-DC :
```
dig @192.168.10.50 -x 192.168.10.20
```
→ réponse complète et correcte : `20.10.168.192.in-addr.arpa. 3600 IN PTR ubuntu-01.cyberlab.local.` Le `dig -x` sans `@` interrogeait le résolveur **stub** local (`127.0.0.53`, systemd-resolved), qui a visiblement tronqué l'affichage — pas un défaut de configuration côté WIN-AD-DC01.

### Ce qu'il faut retenir

- Une IP statique ne reçoit jamais de PTR automatiquement : seule la DDNS liée au DHCP met à jour les zones toute seule. Sur une machine statique, c'est à l'admin de créer l'enregistrement à la main.
- La case « Créer un enregistrement de pointeur (PTR) associé », lors de la création d'un hôte (A), évite de dupliquer le travail dans les deux zones séparément — à condition que la zone inversée existe déjà.
- Avant de conclure à une mauvaise configuration DNS, vérifier la source de la réponse : un résolveur stub local (comme `127.0.0.53` sous Ubuntu) peut afficher une version différente de ce que le serveur autoritaire renvoie réellement. Interroger directement le serveur autoritaire (`dig @<IP serveur> ...`) lève le doute.


**Test de panne complète (les deux serveurs coupés) :**

![Panne DHCP](img/labo/10-panne-dhcp.png)

Sur Win-Client : `ipconfig /release` réussit instantanément (plus aucun serveur à prévenir), mais `ipconfig /renew` échoue après un long délai d'attente : *« Impossible de contacter votre serveur DHCP. Le délai d'attente de la demande a expiré. »* La machine retombe en adresse **APIPA**, et — détail notable — **exactement la même** que lors de l'incident annexe (`169.254.214.178`). Windows ne tire pas une adresse APIPA au hasard à chaque fois : il garde en mémoire la dernière utilisée et vérifie juste par ARP qu'elle est toujours libre avant de la réattribuer.

**Retour à la normale :** les deux services relancés (`systemctl start isc-dhcp-server` sur Ubuntu-DC, service **Serveur DHCP** redémarré sur WIN-AD-DC01), puis nouveau `ipconfig /renew` sur Win-Client :

![Retour à la normale](img/labo/11-retour-normal.png)

Bail obtenu normalement, `192.168.10.201`.

### Ce qu'il faut retenir

- Tant qu'un bail n'est pas explicitement libéré, un client DHCP ne perd pas son IP à la première absence de réponse : il tente d'abord un renouvellement discret en unicast (timers T1/T2), et ne retombe en APIPA que si ça échoue aussi, souvent proche de l'expiration du bail.
- Avec deux serveurs DHCP sur le même réseau, couper un seul des deux ne provoque pas de vraie panne pour un nouveau client — l'autre peut répondre à sa place. Pour un test de dépannage propre, il faut couper tous les serveurs concernés.
- Une adresse APIPA (`169.254.0.0/16`) signifie qu'aucun serveur DHCP n'a répondu dans les temps — le message Windows est explicite (« délai d'attente de la demande a expiré »), pas la peine de deviner.
- Windows réutilise sa dernière adresse APIPA (vérifiée libre par ARP) plutôt que d'en tirer une nouvelle au hasard à chaque auto-configuration.
- Ne pas confondre le service **Client DHCP** (système, présent partout, protégé) et le service **Serveur DHCP** (le rôle installé en Exercice 4) dans la console Services — seul le second doit être arrêté pour ce test.


