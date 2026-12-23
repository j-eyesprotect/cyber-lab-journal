---
title: Méthode de diagnostic réseau, appliquée au labo CYBER-LAB
aliases: [journal diagnostic réseau, pannes CYBER-LAB]
---

# Méthode de diagnostic réseau, appliquée au labo CYBER-LAB

## Contexte

Ce document rassemble des pannes rencontrées sur mon labo et la façon dont elles ont été diagnostiquées. Chaque cas est repris avec la même méthode, étage par étage.

## La méthode

| Étage | Question posée | Exemples d'outils (Linux / Windows) |
|---|---|---|
| 1. Interface | La carte est-elle active et branchée ? | `ip -br link` / `Get-NetAdapter` |
| 2. Adresse | L'adresse est-elle la bonne ? | `ip -br addr` / `ipconfig /all` |
| 3. Route | Existe-t-il un chemin vers la cible ? | `ip route` / `route print` |
| 4. Connectivité | La cible répond-elle ? | `ping` |
| 5. Service | Le service attendu répond-il ? | `ss -tlnp`, `curl` / `Test-NetConnection` |

On vérifie de bas en haut, on observe avant de modifier, on change une seule chose à la fois, puis on reteste jusqu'au service.

## Le labo

| Machine | Adresse (réseau interne) | Rôle |
|---|---|---|
| Ubuntu-DC | `192.168.10.10` | DHCP (`.100` à `.200`) |
| WIN-AD-DC01 | `192.168.10.50` | Active Directory, DNS, DHCP (`.201` à `.240`) |
| Win-Client | attribuée par DHCP | Poste client Windows 11 |
| Ubuntu-websrv | `192.168.10.60` | Serveur web Apache (aussi en host-only : `192.168.56.60`) |

## Relevé de référence depuis Win-Client (23/12/2026)

Avant de chercher des pannes, on note à quoi ressemble un état qui fonctionne.

| Élément | Valeur relevée |
|---|---|
| Carte | `Ethernet 2`, `Up` |
| Adresse | `192.168.10.101/24` |
| Serveur DHCP | `192.168.10.10` (Ubuntu-DC) |
| Serveur DNS | `192.168.10.50` (WIN-AD-DC01) |
| Passerelle | aucune (réseau interne isolé) |
| `ping 192.168.10.60` et `ping 192.168.10.50` | 4 réponses sur 4 |

Un premier `nslookup` a échoué (`DNS request timed out`). Un nouvel essai a fonctionné. La cause du premier échec n'a pas été identifiée.

## Cas observé : HTTPS en échec depuis le réseau interne

**Contexte** : le site est accessible par Internet depuis un téléphone. On le teste depuis Win-Client, sur le réseau interne, sans Internet.

| Test | Résultat | Explication |
|---|---|---|
| `curl.exe -I http://192.168.10.60` | code `200` | le serveur web répond |
| `curl.exe -I https://192.168.10.60` | `SEC_E_WRONG_PRINCIPAL` | le certificat est au nom du site, pas à son adresse IP |
| `curl.exe -I http://journal-lab.duckdns.org` | `Could not resolve host` | le nom public n'est pas résolu sans Internet |
| `curl.exe --resolve` (bon nom, adresse interne) | `CRYPT_E_REVOCATION_OFFLINE` | Windows ne peut pas vérifier sans Internet si le certificat a été révoqué |

**Ce que ça m'a appris** : un même site peut fonctionner par un chemin et pas par un autre.


## Cas 1 : SSH refusé depuis le PC hôte

**Symptôme** : depuis le PC Windows, la connexion SSH vers Ubuntu-websrv échoue avant même la demande de mot de passe.

```
ssh: connect to host 192.168.56.60 port 22: Permission denied
```

**Diagnostic** : `ping 192.168.56.60` et `ipconfig` depuis le PC, la machine qui constate la panne.

**Cause** : ProtonVPN, actif sur le PC. Son blocage de sécurité (kill switch) coupait aussi le trafic vers le réseau local.

**Résolution** : VPN coupé le temps de la connexion.

**Ce que ça m'a appris** : le blocage peut être sur la machine qui demande, pas seulement sur le serveur. Sans demande de mot de passe, l'authentification n'a pas commencé : inutile de chercher une erreur de mot de passe.

## Cas 2 : un nom introuvable après un bail DHCP

**Symptôme** : la recherche inverse de l'adresse de Win-Client (`192.168.10.101`) répond `NXDOMAIN`, alors que le poste communique normalement.

**Diagnostic** : les étages 1 à 4 sont bons. L'adresse `.101` appartient à la plage d'Ubuntu-DC : c'est donc lui qui l'a fournie, et non WIN-AD-DC01.

**Cause** : deux serveurs DHCP cohabitent sur le réseau et le client accepte la première offre valide. Le DHCP d'Ubuntu-DC ne met pas le DNS à jour (pas de DDNS configurée), donc aucun enregistrement PTR n'a été créé.

**Résolution** : arrêt temporaire de `isc-dhcp-server` sur Ubuntu-DC, puis `ipconfig /release` et `ipconfig /renew` sur Win-Client, qui a alors reçu `192.168.10.201` de WIN-AD-DC01. Ce n'est pas définitif : si les deux serveurs tournent, le problème peut revenir.

**Ce que ça m'a appris** : un symptôme DNS peut avoir sa cause dans le DHCP.

## Cas 3 : site web inaccessible

**Symptôme** : depuis le PC hôte, le site hébergé sur Ubuntu-websrv ne s'affiche pas (redirection de port VirtualBox vers la VM).

**Diagnostic**, sur la VM :

1. `sudo tcpdump -i enp0s9 -vv port 80` : les demandes de connexion (`SYN`) arrivent, aucune réponse (`SYN-ACK`) ne repart.
2. `sudo ss -tlnp` : Apache écoute bien sur `*:80`.
3. `sudo ufw status verbose` : pare-feu actif, aucune règle pour les ports 80 et 443.

**Cause** : UFW jetait les demandes avant qu'elles atteignent Apache.

**Résolution** :

```
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
```

**Ce que ça m'a appris** : un service qui écoute n'est pas forcément joignable. Et voir le `SYN` dans `tcpdump` n'écarte pas le pare-feu : en entrée, `tcpdump` capture les paquets avant que le pare-feu les filtre.

## Cas 4 : panne DHCP et adresse APIPA

Panne provoquée volontairement, les deux serveurs DHCP étant arrêtés.

**Symptôme** : sur Win-Client, `ipconfig /release` réussit, puis `ipconfig /renew` échoue (*« Impossible de contacter votre serveur DHCP »*). La machine a l'adresse `169.254.214.178` (APIPA).

**Diagnostic** : la carte est active (une adresse APIPA n'est attribuée qu'à une carte active), mais aucun serveur DHCP ne répond. On vérifie les deux :

- Ubuntu-DC : `sudo systemctl status isc-dhcp-server`
- WIN-AD-DC01 : service **Serveur DHCP** dans `services.msc` (à ne pas confondre avec **Client DHCP**)

**Résolution** : redémarrage des deux services (`sudo systemctl start isc-dhcp-server` et **Serveur DHCP**), puis `ipconfig /renew`. Bail obtenu : `192.168.10.201`.

**Ce que ça m'a appris** : avec deux serveurs DHCP, en couper un seul ne garantit pas une panne, l'autre peut répondre. Et l'étage où l'on voit le symptôme n'est pas toujours celui de la cause.

## Cas 5 : un nom tronqué selon le résolveur interrogé

**Symptôme** : sur Ubuntu-DC, `dig -x 192.168.10.20` répond `ubuntu-01.` sans le domaine, alors que l'enregistrement est complet sur WIN-AD-DC01.

**Diagnostic** : `dig` passe par défaut par le résolveur local (`127.0.0.53`, `systemd-resolved`). On le contourne en interrogeant directement le serveur DNS :

```
dig @192.168.10.50 -x 192.168.10.20
```

La réponse est complète : `ubuntu-01.cyberlab.local.`

**Cause** : l'affichage tronqué venait du résolveur local, pas du serveur DNS. Aucune correction à faire côté WIN-AD-DC01.

**Ce que ça m'a appris** : avant de corriger un serveur, vérifier qui a réellement répondu.

## Les règles d'une panne contrôlée

Une panne contrôlée est une panne qu'on provoque exprès pour s'entraîner à la trouver et à la réparer.

1. **Prendre un instantané (snapshot) de la VM avant.** C'est une photo de la machine, à laquelle on peut revenir. Revenir en arrière efface aussi tout ce qui a été fait depuis.
2. **Provoquer une seule panne, réversible, et la noter** (commande pour casser, commande pour réparer).
3. **Diagnostiquer avec les cinq étages**, comme si on ne connaissait pas la cause.
4. **Réparer, puis vérifier le retour à la normale** jusqu'au service.

Précautions sur Ubuntu-websrv :

- Ne pas toucher à la carte host-only : c'est l'accès d'administration depuis le PC.
- La VM est exposée à Internet : ne jamais affaiblir SSH ou le pare-feu pour fabriquer une panne.
