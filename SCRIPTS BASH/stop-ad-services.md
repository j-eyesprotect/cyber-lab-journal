---
tags: [TSSR, script, bash, systemd, active-directory]
---

# stop-ad-services.sh : arrêter les services liés à l'Active Directory

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

Arrête `smbd`, `sssd` et `winbind`, puis affiche leur état. Pendant ce temps, les partages de fichiers et les comptes du domaine ne sont plus disponibles sur `Ubuntu-DC`. Le compte local `admincyber` continue de fonctionner.

- Machine : `Ubuntu-DC`
- Emplacement : `/usr/local/bin/stop-ad-services.sh`
- Copie dans le Vault : `Scripts/ubuntu-dc/stop-ad-services.sh`

## Lancer

```bash
sudo /usr/local/bin/stop-ad-services.sh
```

## Le script, commenté

La partie nouvelle est la ligne d'arrêt :

```bash
# Arrête les trois services l'un après l'autre
# && : la commande suivante ne part que si la précédente a réussi
sudo systemctl stop smbd && sudo systemctl stop sssd && sudo systemctl stop winbind
```

La suite est la même vérification que dans [[status-ad-services]] : lecture de l'état avec `is-active`, puis affichage en vert ou en rouge.

**Limite :** si l'arrêt de `smbd` échoue, à cause de `&&` les deux autres ne sont pas arrêtés. L'affichage final le montre.

## Résultat obtenu (24/12/2026)

![Arrêt des trois services](img/stop-ad-services.png)

Les trois sont `inactive`. Pour les relancer : [[start-ad-services]].
