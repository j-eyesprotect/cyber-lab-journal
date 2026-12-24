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
