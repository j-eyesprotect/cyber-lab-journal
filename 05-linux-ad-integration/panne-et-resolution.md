# Panne et résolution — Rupture du secret de confiance Winbind ↔ AD

## Contexte

`Ubuntu-DC` est un serveur Linux membre du domaine `CYBERLAB.LOCAL`, utilisant Samba (`security = ads`) pour partager des dossiers accessibles par les comptes AD, avec résolution d'identité via `winbind` (backend `idmap` en mode `rid`).

## Symptôme observé

Un utilisateur du domaine (`pmoreau`, groupe `direction`), déjà ouvert sur une session Windows (`Win-Client`), ne parvenait plus à accéder à son partage réseau (`\\ubuntu-dc\direction`) : Windows demandait un mot de passe et le refusait systématiquement, alors que :
- le compte était bien membre du bon groupe AD,
- le service Samba (`smbd`) tournait normalement côté serveur,
- un autre utilisateur (`cpetit`) avait accédé sans problème à son propre partage quelques minutes plus tôt, sur la même machine.

## Démarche de diagnostic

1. **Vérification du secret de confiance winbind** (la relation cryptographique entre le serveur Linux et le contrôleur de domaine) :
   ```
   wbinfo -t
   ```
   → échec : `WBC_ERR_WINBIND_NOT_AVAILABLE`

2. **Redémarrage simple du service `winbind`** (fix habituel pour ce type de panne, déjà rencontré après une pause prolongée de VM) :
   ```
   sudo systemctl restart winbind
   ```
   → le service redémarre proprement (processus actifs, domain children visibles), mais `wbinfo -t` échoue toujours. Donc **pas un simple problème de timing au démarrage** cette fois.

3. **Analyse des logs Samba** :
   - `/var/log/samba/log.winbindd` → uniquement du bruit bénin (`Could not convert sid S-0-0`, normal sur un serveur membre).
   - `/var/log/samba/log.wb-CYBERLAB` (log spécifique au domaine) → ligne clé :
     ```
     RPC fault code DCERPC_NCA_S_FAULT_INVALID_TAG received from host WIN-AD-DC01.cyberlab.local!
     ```
     Cette erreur de protocole RPC, au moment précis de la vérification du secret, indique que **le mot de passe du compte machine stocké côté Samba ne correspond plus à celui attendu par le contrôleur de domaine** (canal sécurisé / "secure channel" cassé).

## Cause racine

Le secret de confiance Samba (distinct de la configuration Kerberos gérée par `sssd`/`realmd` pour les connexions Linux) s'est désynchronisé entre `Ubuntu-DC` et `WIN-AD-DC01`. Ce canal est spécifique à Samba/winbind (authentification SMB) — une rupture ici n'affecte pas la connexion Linux elle-même (SSH, sudo), seulement l'accès aux partages et la résolution d'identité via winbind.

## Résolution

Ré-exécution du join côté Samba (différent du `realm join` utilisé pour Kerberos/sssd) :
```
sudo net ads join -U Administrateur
```
⚠️ Point de confusion rencontré : ce mot de passe est celui du **compte Administrateur du domaine Windows AD**, pas celui du compte local Linux (`admincyber`) utilisé pour `sudo`. Deux systèmes d'identité totalement distincts.

Une fois le join réussi (`Joined 'UBUNTU-DC' to dns domain 'cyberlab.local'`), redémarrage de `winbind` pour qu'il recharge le nouveau secret en mémoire :
```
sudo systemctl restart winbind
```

Validation :
```
wbinfo -t        # confirme la confiance rétablie
wbinfo -i pmoreau # confirme la résolution de l'utilisateur
```

Accès au partage `direction` de nouveau fonctionnel pour `pmoreau` côté `Win-Client`.

## Points clés à retenir

- **`net ads join`** (côté Samba/winbind) et **`realm join`** (côté sssd/Kerberos pour les connexions Linux) sont deux mécanismes de jonction au domaine indépendants, avec leurs propres secrets stockés séparément. Une panne sur l'un n'implique pas forcément une panne sur l'autre.
- Toujours **redémarrer `winbind`** après un nouveau `net ads join` : le service garde l'ancien secret en mémoire tant qu'il n'est pas relancé, même si le fichier sur disque est à jour.
- Deux fichiers de log à connaître pour diagnostiquer ce type de panne :
  - `/var/log/samba/log.winbindd` — logs généraux, souvent du bruit sans gravité.
  - `/var/log/samba/log.wb-<NOM_DU_DOMAINE>` — logs spécifiques aux échanges RPC avec le contrôleur de domaine, où apparaissent les vraies erreurs de confiance/connexion.
- Bien distinguer les deux mots de passe en jeu : celui du compte Linux local (`sudo`) et celui du compte Administrateur du domaine AD — deux référentiels d'identité séparés, même si leur nom peut prêter à confusion.
