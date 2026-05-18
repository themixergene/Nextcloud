# Nextcloud sur Azure — Déploiement Académique (IaaS)

Déploiement complet de **Nextcloud 28** sur Microsoft Azure avec Apache, PHP 8.2, MariaDB 10.6, Redis 7, TLS Let's Encrypt, Fail2ban, UFW, 2FA et sauvegarde automatisée.

---

## Architecture

```
Internet
    │
    ▼ HTTPS (443)
┌─────────────────────────────────────────┐
│          Azure — France Central          │
│                                         │
│  ┌─────────────┐    NSG nsg-nextcloud   │
│  │  IP Publique │◄── SSH(22)/HTTP/HTTPS │
│  │  Statique   │                        │
│  └──────┬──────┘                        │
│         │                               │
│  VNet vnet-nextcloud (10.0.0.0/16)     │
│  └── Subnet snet-web (10.0.1.0/24)     │
│       └── VM vm-nextcloud (B2s)         │
│            ├── OS Disk 30 Go (Premium)  │
│            └── Data Disk 128 Go (P10)   │
│                 └── /var/nextcloud_data │
│                                         │
│  ┌── Stack applicative (dans la VM) ─┐  │
│  │  Apache 2.4 + PHP 8.2 (mod_php)   │  │
│  │  MariaDB 10.6 (localhost)          │  │
│  │  Redis 7 (socket Unix)             │  │
│  │  Nextcloud 28 (/var/www/nextcloud) │  │
│  │  Certbot (Let's Encrypt)           │  │
│  │  UFW + Fail2ban                    │  │
│  └────────────────────────────────────┘  │
│                                         │
│  Azure Backup Vault (rétention 30j)     │
│  Azure Monitor + Log Analytics           │
└─────────────────────────────────────────┘
```

---

## Prérequis

| Outil | Version minimale | Installation |
|---|---|---|
| Azure CLI | ≥ 2.50 | `curl -sL https://aka.ms/InstallAzureCLIDeb \| sudo bash` |
| Bash | ≥ 5.0 | Préinstallé sur Ubuntu 22.04 |
| `ssh-keygen` | — | `ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa` |
| Souscription Azure | Active | Portail Azure |

---

## Démarrage rapide

```bash
# 1. Cloner / copier le projet
cd nextcloud-azure/

# 2. Configurer les variables
cp .env.example .env
nano .env          # remplir TOUTES les variables vides

# 3. Rendre les scripts exécutables
find . -name "*.sh" -exec chmod +x {} \;

# 4. Se connecter à Azure
az login
az account set --subscription "$AZURE_SUBSCRIPTION_ID"

# 5. Lancer le déploiement
./deploy-all.sh
```

---

## Ordre d'exécution détaillé

### Phase 1 — Machine locale (Azure CLI)

```bash
# Provisionnement de l'infrastructure
bash 01-azure-provisioning/01-create-resource-group.sh
bash 01-azure-provisioning/02-create-network.sh
bash 01-azure-provisioning/03-create-vm.sh
bash 01-azure-provisioning/04-attach-data-disk.sh
bash 01-azure-provisioning/05-configure-nsg.sh
```

### Phase 2 — Sur la VM (SSH)

```bash
# Se connecter à la VM
ssh azureuser@<IP-PUBLIQUE>

# Copier le projet sur la VM
scp -r nextcloud-azure/ azureuser@<IP>:~/
cd nextcloud-azure/
sudo cp .env.example .env && sudo nano .env

# Configuration système
sudo bash 02-system-setup/01-update-system.sh
sudo bash 02-system-setup/02-mount-data-disk.sh
sudo bash 02-system-setup/03-install-lamp.sh
sudo bash 02-system-setup/04-configure-mariadb.sh
sudo bash 02-system-setup/05-configure-php.sh
sudo bash 02-system-setup/06-configure-redis.sh

# Installation Nextcloud
sudo bash 03-nextcloud-install/01-download-nextcloud.sh
sudo bash 03-nextcloud-install/02-install-nextcloud.sh
sudo bash 03-nextcloud-install/03-configure-apache-vhost.sh
sudo bash 03-nextcloud-install/04-enable-https-letsencrypt.sh
sudo bash 03-nextcloud-install/05-post-install-tuning.sh

# Sécurité
sudo bash 04-security/01-configure-ufw.sh
sudo bash 04-security/02-configure-fail2ban.sh
sudo bash 04-security/03-harden-ssh.sh   # ⚠ vérifier votre clé SSH avant !
sudo bash 04-security/04-enable-2fa.sh

# Utilisateurs
sudo bash 05-users-and-groups/create-groups.sh
sudo DEFAULT_USER_PASS='TempPass123!' bash 05-users-and-groups/create-users.sh
sudo bash 05-users-and-groups/set-quotas.sh
```

### Phase 3 — Machine locale (Azure CLI)

```bash
# Monitoring et sauvegarde
bash 06-monitoring/install-azure-agent.sh
bash 06-monitoring/enable-azure-monitor.sh
bash 07-backup/configure-azure-backup.sh
```

---

## Fichier `.env`

Toutes les variables sensibles sont centralisées dans `.env` à la racine du projet.

**Ne commitez jamais `.env` dans Git.** Ajoutez `.env` dans `.gitignore`.

Variables obligatoires à remplir avant tout déploiement :

| Variable | Exemple | Description |
|---|---|---|
| `AZURE_SUBSCRIPTION_ID` | `xxxxxxxx-xxxx-...` | ID de votre souscription Azure |
| `NEXTCLOUD_DB_PASS` | `P@ssw0rd!Secure` | Mot de passe base MariaDB |
| `NEXTCLOUD_ADMIN_PASS` | `AdminNC@2024!` | Mot de passe admin Nextcloud |
| `LETSENCRYPT_EMAIL` | `admin@ecole.fr` | Email pour les alertes Let's Encrypt |
| `SSH_SOURCE_IP` | `203.0.113.10/32` | Votre IP pour SSH (restreindre le NSG) |

---

## Temps estimé de déploiement

| Phase | Durée estimée |
|---|---|
| Provisionnement Azure (Phase 1) | ~5 min |
| Configuration système (Phase 2 - setup) | ~8 min |
| Installation Nextcloud (Phase 2 - app) | ~7 min |
| Sécurité + utilisateurs (Phase 2 - sec) | ~5 min |
| Monitoring + backup Azure (Phase 3) | ~5 min |
| **Total** | **~30 min** |

---

## Commande unique

```bash
cp .env.example .env && nano .env && ./deploy-all.sh
```

---

## Structure du projet

```
nextcloud-azure/
├── README.md                          ← Ce fichier
├── .env.example                       ← Template des variables
├── deploy-all.sh                      ← Orchestrateur principal
├── lib/
│   └── common.sh                      ← Fonctions partagées (log, validation)
├── 01-azure-provisioning/             ← Scripts Azure CLI (local)
├── 02-system-setup/                   ← Configuration Ubuntu (sur VM)
├── 03-nextcloud-install/              ← Installation Nextcloud (sur VM)
├── 04-security/                       ← UFW, Fail2ban, SSH, 2FA
├── 05-users-and-groups/               ← Utilisateurs et groupes
├── 06-monitoring/                     ← Azure Monitor Agent
├── 07-backup/                         ← Sauvegarde locale + Azure
└── 08-occ-cheatsheet/                 ← Référence commandes occ
```

---

## Troubleshooting

### La VM est inaccessible en SSH

```bash
# Vérifier l'IP publique
az network public-ip show --name pip-nextcloud --resource-group rg-nextcloud-prod --query ipAddress -o tsv

# Vérifier les règles NSG
az network nsg rule list --nsg-name nsg-nextcloud --resource-group rg-nextcloud-prod --output table

# Réinitialiser l'accès SSH via Azure (en dernier recours)
az vm user update --name vm-nextcloud --resource-group rg-nextcloud-prod \
  --username azureuser --ssh-key-value ~/.ssh/id_rsa.pub
```

### Nextcloud affiche "Trusted domain error"

```bash
sudo -u www-data php /var/www/nextcloud/occ config:system:get trusted_domains
sudo -u www-data php /var/www/nextcloud/occ config:system:set trusted_domains 1 --value="votre-domaine.fr"
```

### Let's Encrypt échoue

```bash
# Vérifier que le domaine résout vers l'IP publique
dig +short nextcloud-isi.francecentral.cloudapp.azure.com

# Tester la connectivité port 80
curl -I http://nextcloud-isi.francecentral.cloudapp.azure.com

# Relancer Certbot manuellement
sudo certbot --apache -d nextcloud-isi.francecentral.cloudapp.azure.com
```

### MariaDB ne démarre pas

```bash
sudo systemctl status mariadb
sudo journalctl -xe -u mariadb
# Réparer les tables
sudo mysqlcheck --all-databases --repair -u root
```

### Redis ne répond pas

```bash
sudo systemctl status redis-server
ls -la /var/run/redis/
# Vérifier les permissions
sudo -u www-data redis-cli -s /var/run/redis/redis-server.sock ping
```

### Vérification de santé globale

```bash
sudo bash 06-monitoring/health-check.sh
```

---

## Suppression complète (teardown)

```bash
# IRRÉVERSIBLE — supprime TOUTES les ressources Azure
bash 01-azure-provisioning/teardown.sh
```

---

## Références

- [Documentation officielle Nextcloud](https://docs.nextcloud.com/)
- [Azure CLI Reference](https://docs.microsoft.com/fr-fr/cli/azure/)
- [Let's Encrypt / Certbot](https://certbot.eff.org/)
- [Nextcloud occ Command Reference](https://docs.nextcloud.com/server/latest/admin_manual/configuration_server/occ_command.html)
