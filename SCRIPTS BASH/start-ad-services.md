---
tags: [TSSR, script, bash, systemd, active-directory]
---

# start-ad-services.sh : démarrer les services liés à l'Active Directory

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

Démarre `smbd`, `sssd` et `winbind`, puis affiche leur état.

- Machine : `Ubuntu-DC`
- Emplacement : `/usr/local/bin/start-ad-services.sh`
- Copie dans le Vault : `Scripts/ubuntu-dc/start-ad-services.sh`

## Lancer

```bash
sudo /usr/local/bin/start-ad-services.sh
```

## Le script, commenté

La partie nouvelle est la ligne de démarrage :

```bash
# Démarre les trois services l'un après l'autre
# && : la commande suivante ne part que si la précédente a réussi
sudo systemctl start smbd && sudo systemctl start sssd && sudo systemctl start winbind
```

La suite est la même vérification que dans [[status-ad-services]].

**Limite :** si `smbd` ne démarre pas, à cause de `&&` les deux autres ne sont pas lancés.

## Résultat obtenu (24/12/2026)

![Démarrage des trois services](img/start-ad-services.png)

Les trois sont de nouveau `active`, après [[stop-ad-services]].

## À corriger

Le titre affiché dit « démmarrage services sssd et winbind » : il y a une faute et `smbd` manque.
