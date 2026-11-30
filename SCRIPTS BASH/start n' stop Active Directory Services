**#Start-ad-servcies.sh**



**```**

**#!/bin/bash**



**echo "===== démmarrage services sssd et winbind ====="**





**sudo systemctl start smbd \&\& sudo systemctl start sssd \&\& sudo systemctl start winbind**



**statut\_smbd=$(sudo systemctl is-active smbd)**

**statut\_sssd=$(sudo systemctl is-active sssd)**

**statut\_winbind=$(sudo systemctl is-active winbind)**



**if \[ "$statut\_smbd" = "active" ]; then**

&#x20; **echo -e "smbd: \\033\[32mactive\\033\[0m"**

**else**

&#x20;**echo -e "smbd: \\033\[31minactive\\033\[0m"**

**fi**





**if \[ "$statut\_sssd" = "active" ]; then**

&#x20; **echo -e "sssd: \\033\[32mactive\\033\[0m"**

**else**

&#x20;**echo -e "sssd: \\033\[31minactive\\033\[0m"**

**fi**





**if \[ "$statut\_winbind" = "active" ]; then**

&#x20; **echo -e "winbind: \\033\[32mactive\\033\[0m"**

**else**

&#x20;**echo -e "winbind: \\033\[31minactive\\033\[0m"**

**fi**



**```**





**#Stop-ad-services.sh**



**```**

**#!/bin/bash**



**echo "===== Arrêt services smbd, sssd et winbind ====="**



**sudo systemctl stop smbd \&\& sudo systemctl stop sssd \&\& sudo systemctl stop winbind**





**statut\_smbd=$(sudo systemctl is-active smbd)**

**statut\_sssd=$(sudo systemctl is-active sssd)**

**statut\_winbind=$(sudo systemctl is-active winbind)**



**if \[ "$statut\_smbd" = "active" ]; then**

&#x20; **echo -e "smbd: \\033\[32mactive\\033\[0m"**

**else**

&#x20;**echo -e "smbd: \\033\[31minactive\\033\[0m"**

**fi**





**if \[ "$statut\_sssd" = "active" ]; then**

&#x20; **echo -e "sssd: \\033\[32mactive\\033\[0m"**

**else**

&#x20;**echo -e "sssd: \\033\[31minactive\\033\[0m"**

**fi**





**if \[ "$statut\_winbind" = "active" ]; then**

&#x20; **echo -e "winbind: \\033\[32mactive\\033\[0m"**

**else**

&#x20;**echo -e "winbind: \\033\[31minactive\\033\[0m"**

**fi**

**```**



**#status-ad-services.sh**



**```**

**#!/bin/bash**

**echo "===== Status des services Active Directory ====="**





**statut\_smbd=$(sudo systemctl is-active smbd)**

**statut\_sssd=$(sudo systemctl is-active sssd)**

**statut\_winbind=$(sudo systemctl is-active winbind)**



**if \[ "$statut\_smbd" = "active" ]; then**

&#x20; **echo -e "smbd: \\033\[32mactive\\033\[0m"**

**else**

&#x20;**echo -e "smbd: \\033\[31minactive\\033\[0m"**

**fi**





**if \[ "$statut\_sssd" = "active" ]; then**

&#x20; **echo -e "sssd: \\033\[32mactive\\033\[0m"**

**else**

&#x20;**echo -e "sssd: \\033\[31minactive\\033\[0m"**

**fi**





**if \[ "$statut\_winbind" = "active" ]; then**

&#x20; **echo -e "winbind: \\033\[32mactive\\033\[0m"**

**else**

&#x20;**echo -e "winbind: \\033\[31minactive\\033\[0m"**

**fi**

**```**





