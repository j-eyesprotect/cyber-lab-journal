---
tags: [TSSR, script, bash, systemd, active-directory]
---

# status-ad-services.sh : état des services liés à l'Active Directory

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

En une seule commande, voir si les 3 services qui relient `Ubuntu-DC` au domaine tournent. Il **ne modifie rien**.

| Service | Rôle |
|---|---|
| `smbd` | partage les fichiers (Samba) |
| `sssd` | gère l'authentification et les comptes venant du domaine |
| `winbind` | fait reconnaître à Linux les utilisateurs et groupes Windows |

- Machine : `Ubuntu-DC`
- Emplacement : `/usr/local/bin/status-ad-services.sh`
- Copie dans le Vault : `Scripts/ubuntu-dc/status-ad-services.sh`

## Lancer

```bash
sudo /usr/local/bin/status-ad-services.sh
```
`sudo` est nécessaire : le fichier appartient à `root`, les autres comptes ne peuvent pas le lire.

## Le script, commenté

```bash
#!/bin/bash
echo "===== Status des services Active Directory ====="

# Range dans une variable la réponse de systemctl : active, inactive, failed...
statut_smbd=$(sudo systemctl is-active smbd)
statut_sssd=$(sudo systemctl is-active sssd)
statut_winbind=$(sudo systemctl is-active winbind)

# Si la réponse est "active", affichage en vert, sinon en rouge
if [ "$statut_smbd" = "active" ]; then
  echo -e "smbd: \033[32mactive\033[0m"
else
  echo -e "smbd: \033[31minactive\033[0m"
fi

# Même test pour sssd
if [ "$statut_sssd" = "active" ]; then
  echo -e "sssd: \033[32mactive\033[0m"
else
  echo -e "sssd: \033[31minactive\033[0m"
fi

# Même test pour winbind
if [ "$statut_winbind" = "active" ]; then
  echo -e "winbind: \033[32mactive\033[0m"
else
  echo -e "winbind: \033[31minactive\033[0m"
fi
```

## Les notions

| Écriture | Signification |
|---|---|
| `$( ... )` | exécute la commande et récupère son résultat |
| `"$statut_smbd"` | le contenu de la variable, entre guillemets |
| `[ a = b ]` | test : a est-il égal à b ? |
| `if ... else ... fi` | si, sinon, fin du si |
| `echo -e` | interprète les codes spéciaux comme `\033` |
| `\033[32m` / `\033[31m` | passe en vert / en rouge |
| `\033[0m` | revient à la couleur normale |

## Résultat obtenu (24/12/2026)

![Les trois services actifs](img/status-ad-services.png)

Les 3 services sont `active`.

### Quand les services sont arrêtés

Même script, lancé après [[stop-ad-services]] :

![Les trois services inactifs](img/status-ad-services-inactif.png)

**Limite :** tout ce qui n'est pas `active` (arrêté ou en échec) s'affiche « inactive ». Pour connaître la raison : `systemctl status nom` puis `journalctl -u nom`.

`active` veut dire que le service tourne, pas forcément qu'il fonctionne bien.
