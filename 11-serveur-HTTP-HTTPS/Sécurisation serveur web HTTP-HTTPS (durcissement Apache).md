# Sécurisation du serveur web HTTP/HTTPS — durcissement Apache

**Contexte :** serveur Apache auto-hébergé (`journal-lab.duckdns.org`), VM Ubuntu derrière la box perso en NAT, certificat Let's Encrypt. Suite pratique du cours `06 - Serveur web HTTP-HTTPS.md` — ce fichier couvre l'audit de sécurité et le durcissement réalisés le 24/12/2026.

**Outil utilisé :** [Pentest-Tools.com](https://pentest-tools.com) — Website Vulnerability Scanner (version Light, gratuite, sans compte).

---

## 1. Premier scan — état initial (24/12/2026, 13:52 UTC+2)

**Résultat : risque global High**

| Sévérité | Nb | Détail |
|---|---|---|
| High | 1 | Apache 2.4.66 — 5 CVE (CVSS 9.8) via détection par version (mod_ssl, mod_http2, mod_rewrite, mod_ldap, buffer underwrite) |
| Low | 3 | Headers manquants : `Referrer-Policy`, `Content-Security-Policy`, `X-Content-Type-Options` |
| Info | 3 | `security.txt` absent · méthode `OPTIONS` activée · version Apache/OS visible dans les headers |

Scan en mode **Light** uniquement : pas de test SQLi/XSS/LFI/RCE, et surtout **pas de découverte de fichiers cachés** (réservée au scan Deep) — donc la page "cachée" du site n'a pas été testée lors de cet audit.

---

## 2. Corrections appliquées

### 2.1 Mise à jour Apache (traite le finding High)

```bash
sudo apt update && sudo apt upgrade apache2
apache2 -v   # vérifier la version après upgrade
```

### 2.2 Ajout des headers de sécurité manquants

Fichier modifié : `/etc/apache2/conf-enabled/security.conf`

```bash
sudo a2enmod headers
```

```apache
Header always set Referrer-Policy "strict-origin-when-cross-origin"
Header always set X-Content-Type-Options "nosniff"
Header always set Content-Security-Policy "default-src 'self'"
```

### 2.3 Restriction des méthodes HTTP (`OPTIONS` activé)

Fichier modifié : `/etc/apache2/sites-enabled/ubuntu-websrv-le-ssl.conf` (vhost port 443, celui qui sert réellement le contenu — le vhost port 80 ne fait qu'une redirection permanente vers le HTTPS via `RewriteRule`).

**⚠️ Piège rencontré :** une première version du bloc ne fonctionnait pas :

```apache
<Directory /var/www/ubuntu-websrv/html>
    Options -Indexes
    AllowOverride None
    Require all granted          ← s'applique à TOUTES les méthodes !

    <LimitExcept GET POST HEAD>
        Require all denied
    </LimitExcept>
</Directory>
```

En Apache, plusieurs directives `Require` dans la même section sont combinées en **OU** par défaut : un `Require all granted` non scopé (hors de tout `<Limit>`) s'applique à toutes les méthodes et l'emporte sur le `Require all denied` du `LimitExcept` pour les méthodes exclues. Résultat : `DELETE` et `OPTIONS` continuaient de passer (confirmé par un `curl -X DELETE` qui renvoyait `405` — c'est-à-dire que la requête n'était même pas bloquée par le contrôle d'accès, juste refusée par le handler de fichier statique).

**Correction finale :**

```apache
<Directory /var/www/ubuntu-websrv/html>
    Options -Indexes
    AllowOverride None

    <Limit GET POST HEAD>
        Require all granted
    </Limit>

    <LimitExcept GET POST HEAD>
        Require all denied
    </LimitExcept>
</Directory>
```

Vérification :
```bash
sudo apache2ctl configtest
sudo systemctl reload apache2
curl -i -X OPTIONS https://journal-lab.duckdns.org/   # → 403 Forbidden ✅
curl -i -X DELETE  https://journal-lab.duckdns.org/   # → 403 Forbidden ✅
curl -i             https://journal-lab.duckdns.org/   # → 200 OK (site toujours accessible) ✅
```

### 2.4 Masquage de la version/signature serveur

Fichier modifié : `/etc/apache2/conf-enabled/security.conf`

**⚠️ Deuxième piège rencontré :** le fichier `security.conf` contenait déjà, en plus des lignes par défaut d'Ubuntu, une paire `ServerTokens Prod` / `ServerSignature Off` ajoutée précédemment juste après le bloc de headers — mais la ligne par défaut `ServerSignature On` (plus bas dans le fichier, après le bloc de commentaires sur l'option `EMail`) apparaissait *après* et l'emportait (dernière directive = celle qui gagne). `ServerTokens Prod` n'avait pas ce problème car sa paire par défaut (`ServerTokens OS`) se trouvait *avant* elle dans le fichier.

**Correction :** changer la valeur de la ligne par défaut plus bas dans le fichier :
```apache
ServerSignature Off
```
(au lieu de `ServerSignature On`), pour que les deux occurrences soient cohérentes.

```bash
sudo apache2ctl configtest && sudo systemctl reload apache2
```

**Leçon à retenir :** quand une directive Apache existe en double dans un même fichier (ou scope), c'est toujours la *dernière occurrence lue* qui fait foi — toujours vérifier l'ordre avant de conclure qu'une modification a été appliquée.

---

## 3. Deuxième scan — vérification (24/12/2026, 14:25 UTC+2)

**Résultat : risque global passé de High à Low**

| Sévérité | Nb | Détail |
|---|---|---|
| Low | 1 | `Content-Security-Policy` présent mais incomplet : `object-src` et `base-uri` non définis |
| Info | 2 | `security.txt` toujours absent (pas de risque réel, juste un canal de signalement) · techno serveur toujours partiellement identifiable |

---

## 4. Reste à faire (non urgent, reporté)

- [ ] **CSP à compléter** — remplacer dans `security.conf` :
  ```apache
  Header always set Content-Security-Policy "default-src 'self'; object-src 'none'; base-uri 'self'"
  ```
- [ ] `security.txt` — volontairement non fait (pas de risque réel, juste un confort pour les chercheurs en sécurité qui voudraient signaler un problème)
- [x] `ServerTokens Prod` / `ServerSignature Off` — fait et vérifié (voir §2.4)
- [ ] Scanner Deep (essai 7 jours) ou outil URL Fuzzer dédié, pour tester la découverte de la page cachée du site — pas encore fait

---

*Document créé le 24/12/2026 suite à l'audit de sécurité du serveur web maison.*
