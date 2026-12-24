# Travaux pratiques : pannes à diagnostiquer

Exercices d'application de la [méthode de diagnostic réseau](../12-methode-diagnostic-reseau/Methode-diagnostic-reseau.md) sur le labo CYBER-LAB.

## Principe

Un script provoque une panne tirée au sort. Je ne connais que le symptôme et je la diagnostique avec les cinq étages : interface, adresse, route, connectivité, service.

## Règles

1. Instantané (snapshot) de la VM avant chaque exercice.
2. Une seule panne à la fois, réversible.
3. Le script permet d'annuler la panne.
4. Retour à la normale vérifié à la fin.

## Script tiré au sort et généré par Claude

Je ne choisis pas la panne et je ne la connais pas au départ : le script [`panne-websrv.sh`](panne-websrv.sh) la tire au sort (ligne `RANDOM`). Le même script sert à chaque exercice sur Ubuntu-websrv. La version ci-dessous est la version complète, avec cinq pannes possibles. Pour l'exercice 2 seulement, la panne de l'exercice 1 avait été retirée du tirage.

```bash
#!/usr/bin/env bash
# Exercice de diagnostic sur Ubuntu-websrv. NE PAS LIRE avant d'avoir trouvé.
#   sudo bash panne-websrv.sh            crée une panne
#   sudo bash panne-websrv.sh reparer    annule la panne
# Ne touche ni à SSH, ni aux cartes réseau, et ne supprime aucun fichier du site.

SITE=journal-lab.duckdns.org
PAGE=/var/www/ubuntu-websrv/html/index.html
CONF=/etc/apache2/sites-available/ubuntu-websrv-le-ssl.conf
ETAT=/root/.panne-websrv
SAUVE=/root/.panne-websrv.conf

stop() { echo "$1" >&2; exit 1; }

code_site() {
  curl -sk -m 5 -o /dev/null -w '%{http_code}' --resolve "$SITE:443:127.0.0.1" "https://$SITE/"
}

sain() {
  systemctl is-active --quiet apache2 || return 1
  [ "$(code_site)" = "200" ] || return 1
  local regles
  regles=$(ufw show added)
  grep -qx 'ufw allow 80/tcp' <<<"$regles" && grep -qx 'ufw allow 443/tcp' <<<"$regles"
}

reparer() {
  [ -f "$ETAT" ] || stop "Aucune panne en cours."
  read -r numero droits < <(base64 -d "$ETAT")
  case "$numero" in
    1) systemctl start apache2 ;;
    2) a2ensite ubuntu-websrv-le-ssl.conf >/dev/null && systemctl reload apache2 ;;
    3) chmod "$droits" "$PAGE" ;;
    4) cp -p "$SAUVE" "$CONF" && systemctl reload apache2 ;;
    5) ufw allow 80/tcp >/dev/null; ufw allow 443/tcp >/dev/null ;;
  esac
  sleep 1
  if sain; then
    rm -f "$ETAT" "$SAUVE"
    echo "Réparé : le site répond de nouveau."
  else
    stop "Le site ne répond toujours pas correctement. Reviens à l'instantané."
  fi
}

[ "$(id -u)" = "0" ] || stop "À lancer avec sudo."
[ "$(hostname)" = "ubuntu-websrv" ] || stop "Ce script est réservé à Ubuntu-websrv."

case "${1:-}" in
  reparer) reparer; exit ;;
  "") ;;
  *) stop "Option inconnue. Utilise : reparer" ;;
esac

if [ -f "$ETAT" ]; then
  sain || stop "Une panne est déjà en cours."
  rm -f "$ETAT" "$SAUVE"
fi
[ -f "$PAGE" ] && [ -f "$CONF" ] || stop "Fichiers du site introuvables : rien n'a été modifié."
sain || stop "Le site n'est pas sain au départ : rien n'a été modifié."

numero=$((RANDOM % 5 + 1))
droits=$(stat -c '%a' "$PAGE")
cp -p "$CONF" "$SAUVE" || stop "Sauvegarde impossible : rien n'a été modifié."
echo "$numero $droits" | base64 > "$ETAT"

case "$numero" in
  1) systemctl stop apache2 ;;
  2) a2dissite ubuntu-websrv-le-ssl.conf >/dev/null && systemctl reload apache2 ;;
  3) chmod 600 "$PAGE" ;;
  4) sed -i 's#^\([[:space:]]*DocumentRoot[[:space:]].*\)/html[[:space:]]*$#\1/htm#' "$CONF" && systemctl reload apache2 ;;
  5) ufw delete allow 80/tcp >/dev/null; ufw delete allow 443/tcp >/dev/null ;;
esac
sleep 1

if sain; then
  rm -f "$ETAT" "$SAUVE"
  stop "La panne n'a pas pris. Préviens Claude."
fi

echo "Ticket : les visiteurs signalent que le site https://$SITE ne fonctionne plus."
echo "À toi de jouer. En cas de blocage : sudo bash panne-websrv.sh reparer"
```

## Exercices

- [Exercice 1 : le site HTTPS ne fonctionne plus](exercice-01-site-https.md)
- [Exercice 2 : le serveur web ne répond plus](exercice-02-apache-arrete.md)
- [Exercice 3 : le site est bloqué](exercice-03-pare-feu.md)
