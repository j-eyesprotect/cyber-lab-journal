---
tags: [TSSR, script, bash, dns]
---

# duck.sh : mise à jour automatique DuckDNS

[[TSSR-Index|← Index TSSR]]

## À quoi il sert

La box peut changer d'adresse IP publique. Ce script dit à DuckDNS : « `journal-lab.duckdns.org` doit pointer vers mon adresse actuelle ».

## Le script

```bash
#!/bin/bash
# duck.sh : met à jour l'adresse IP de journal-lab.duckdns.org
# Machine : Ubuntu-websrv, lancé par cron toutes les 5 minutes (utilisateur admin01)
# Lancement : bash ~/duckdns/duck.sh   (SANS sudo)
# Résultat : OK ou KO dans ~/duckdns/duck.log

# Jeton personnel DuckDNS : secret, ne jamais publier la vraie valeur
TOKEN="TON_TOKEN_ICI"

# echo fabrique une ligne de configuration pour curl : url="..."
# | la transmet à curl
# -s          : n'affiche pas le tableau de progression
# -o fichier  : enregistre la réponse dans le fichier
# -K -        : lit la configuration reçue par le tube
echo "url=\"https://www.duckdns.org/update?domains=journal-lab&token=${TOKEN}&ip=&verbose=true\"" | curl -s -o ~/duckdns/duck.log -K -

# Affiche la réponse directement à l'écran
cat ~/duckdns/duck.log
echo
```

## Explication morceau par morceau

| Morceau | Rôle |
|---|---|
| `#!/bin/bash` | indique que le fichier doit être exécuté par bash |
| `TOKEN="..."` | variable qui contient le jeton, le « mot de passe » du domaine |
| `echo "url=..."` | écrit une ligne de texte, sans rien envoyer sur le réseau |
| `domains=journal-lab` | le sous-domaine à mettre à jour |
| `token=${TOKEN}` | remplacé par la valeur de la variable |
| `ip=` | vide : DuckDNS prend l'adresse d'où vient la demande |
| `\|` | le tube : la sortie d'`echo` devient l'entrée de `curl` |
| `curl` | le programme qui contacte DuckDNS |
| `-s` | silencieux |
| `-o ~/duckdns/duck.log` | écrit la réponse dans ce fichier |
| `-K -` | lit ses réglages depuis l'entrée (`-`), ici la ligne `url=...` |
| `verbose=true` | demande une réponse détaillée (`OK`, adresse IP, état) |
| `cat ...` | affiche le contenu du log à l'écran |
| `echo` | ajoute un retour à la ligne, pour que l'invite ne colle pas à la réponse |

### Pourquoi passer par `echo` et un tube ?
Écrite directement après `curl`, l'adresse (avec le jeton) serait visible dans la liste des processus (`ps aux`). Passée par le tube, elle n'apparaît pas dans les arguments de `curl`.

### Pourquoi `-k` a été retiré
L'ancienne version utilisait `-k`, qui désactive la vérification du certificat. Un intermédiaire pourrait alors se faire passer pour DuckDNS et récupérer le jeton.

## Lancer et vérifier

```bash
bash ~/duckdns/duck.sh
```

| Réponse | Signification |
|---|---|
| `OK` | mise à jour acceptée |
| `KO` | refusée : vérifier le jeton et le nom du domaine |

## Automatisation

```text
*/5 * * * * ~/duckdns/duck.sh >/dev/null 2>&1
```
Toutes les 5 minutes (`crontab -e`, sans `sudo`). Le script doit être exécutable : `chmod 700 ~/duckdns/duck.sh` (lui seul peut le lire, il contient le jeton).

## Erreur rencontrée : lancé avec sudo

![Erreur curl 23 avec sudo](img/duck-erreur-sudo.png)

`Failed to open the file /root/duckdns/duck.log`, puis `curl: (23)`.

**Cause :** avec `sudo`, le script tourne en tant que root, et `~` désigne alors `/root` au lieu de `/home/admin01`. Le dossier `/root/duckdns` n'existe pas, `curl` ne peut pas écrire la réponse.

**Solution :** lancer sans `sudo`. Le script n'a besoin d'aucun droit administrateur.
