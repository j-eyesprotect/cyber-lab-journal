---
tags: [TSSR, journal-github]
source: https://github.com/j-eyesprotect/cyber-lab-journal
---

# Journal GitHub — cyber-lab-journal (j-eyesprotect)

[[TSSR-Index|← Index TSSR]]

Miroir Obsidian du dépôt public [cyber-lab-journal](https://github.com/j-eyesprotect/cyber-lab-journal) : le journal de bord technique officiel du labo CYBER-LAB et de la reconversion TSSR, destiné au portfolio recruteurs. Contenu plus complet et plus à jour que les anciennes fiches "Labo" du dossier TSSR (le labo a évolué : AD, Samba, rsyslog s'y sont ajoutés depuis).

→ [[00-README|Présentation du dépôt (README)]]

## 01 — Infrastructure
- [[virtualbox-setup|Infrastructure VirtualBox du labo]]
- [[01-infrastructure/commandes|Commandes — infrastructure]]

## 02 — Administration Linux
- [[users-permissions-sudo|Utilisateurs, permissions et sudo]]
- [[02-administration-linux/commandes|Commandes — administration Linux]]
- [[exemples-find|Exemples — find]]
- [[exemples-grep|Exemples — grep]]

## 03 — Active Directory
- [[ad-ds-installation|Installation AD DS]]
- [[03-active-directory/commandes|Commandes — Active Directory]]

## 04 — Samba fileserver
- [[partages-departements|Partages par département]]
- [[04-samba-fileserver/commandes|Commandes — Samba]]

## 05 — Intégration Linux / AD
- [[realmd-sssd-winbind|realmd / sssd / winbind]]
- [[panne-et-resolution|Panne et résolution]]
- [[05-linux-ad-integration/commandes|Commandes — intégration Linux-AD]]

## 06 — Logging centralisé
- [[rsyslog-ubuntu01|rsyslog sur Ubuntu-01]]
- [[06-logging-centralise/commandes|Commandes — logging]]

## 07 — SSH hardening
- [[cle-ed25519|Clé ed25519]]
- [[creation-cle-ssh-win-vers-linux|Création clé SSH Windows → Linux]]
- [[07-ssh-hardening/commandes|Commandes — SSH hardening]]
- [[pare-feu-ufw-ssh|Pare-feu (UFW) — restriction de l'accès SSH]]

## 08 — Sauvegarde et restauration
- [[01-arborescence-et-permissions|01 — Arborescence et permissions]]
- [[02-script-copie-minimal|02 — Script copie minimal]]
- [[03-script-conditionnel|03 — Script conditionnel]]
- [[04-rotation-backups|04 — Rotation des sauvegardes]]
- [[05-cronjob|05 — Automatisation avec cron]]
- [[06-sauvegarde-logs-ubuntu-01|06 — Sauvegarde des logs (Ubuntu-01)]]
- [[08-sauvegarde-et-restauration/commandes|Commandes — sauvegarde]]
- [[08-test-restauration-reel|08 — Test de restauration réelle (Phase D)]]
- Connexion SSH DC ↔ 01 :
  - [[01-creation-compte-backupsync|01 — Création compte backupsync]]
  - [[02-cles-ssh-connexion|02 — Clés SSH, connexion]]
  - [[03-securisation-avec-rsync|03 — Sécurisation avec rsync]]
  - [[04-script-transfert-auto-et-cronjob|04 — Script transfert auto et cronjob]]

## 09 — Git
- [[00-introduction|Introduction à Git]]
- [[installation-Git|Installation de Git]]
- [[commandes-Git|Commandes — Git]]
- [[premier-depot-plugin-ableton|Premier dépôt : plugin Ableton]]

## Packet Tracer (Cisco)
- [[topologie-reseau|Topologie réseau]]
- [[packet-tracer/commandes|Commandes — Packet Tracer]]

## Scripts Bash
- [[start-stop-active-directory-services|Start/stop Active Directory Services]]

---
*Importé du dépôt GitHub le 2026-12-03. Pour mettre à jour : re-synchroniser ce dossier depuis le dépôt (ne touche pas aux autres dossiers de TSSR/).*
