#!/bin/bash

echo "===== démmarrage services sssd et winbind ====="


sudo systemctl start smbd && sudo systemctl start sssd && sudo systemctl start winbind 

statut_smbd=$(sudo systemctl is-active smbd)
statut_sssd=$(sudo systemctl is-active sssd)
statut_winbind=$(sudo systemctl is-active winbind)

if [ "$statut_smbd" = "active" ]; then
  echo -e "smbd: \033[32mactive\033[0m"
else
 echo -e "smbd: \033[31minactive\033[0m"
fi


if [ "$statut_sssd" = "active" ]; then
  echo -e "sssd: \033[32mactive\033[0m"
else
 echo -e "sssd: \033[31minactive\033[0m"
fi


if [ "$statut_winbind" = "active" ]; then
  echo -e "winbind: \033[32mactive\033[0m"
else
 echo -e "winbind: \033[31minactive\033[0m"
fi
