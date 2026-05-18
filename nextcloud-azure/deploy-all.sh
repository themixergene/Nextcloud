#!/usr/bin/env bash
# =============================================================================
# Nom : deploy-all.sh
# Rôle : Orchestrateur principal — déploie Nextcloud sur Azure de A à Z
# Usage : cp .env.example .env && nano .env && ./deploy-all.sh
# Prérequis : Azure CLI ≥ 2.50 installé et connecté (az login)
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/deploy.log"
START_TIME=$(date +%s)

# --- Couleurs ---
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

# --- Fonctions de log ---
log()         { echo -e "$*" | tee -a "$LOG_FILE"; }
log_info()    { log "${CYAN}[INFO]${RESET}  $*"; }
log_success() { log "${GREEN}[✓]${RESET}    $*"; }
log_warn()    { log "${YELLOW}[⚠]${RESET}    $*"; }
log_error()   { log "${RED}[✗]${RESET}    $*"; }
log_section() {
  log ""
  log "${CYAN}${BOLD}╔══════════════════════════════════════════════════╗${RESET}"
  log "${CYAN}${BOLD}║  $*${RESET}"
  log "${CYAN}${BOLD}╚══════════════════════════════════════════════════╝${RESET}"
  log ""
}

confirm() {
  echo -e "${YELLOW}${1:-Continuer ?} [o/N]${RESET}"
  read -r answer
  [[ "$answer" =~ ^[oOyY]$ ]]
}

run_script() {
  local script="$1"
  local description="$2"
  log_info "Exécution : $description"
  log_info "→ $script"
  if bash "$script" 2>&1 | tee -a "$LOG_FILE"; then
    log_success "$description : SUCCÈS"
  else
    log_error "$description : ÉCHEC"
    log_error "Consultez $LOG_FILE pour les détails."
    exit 1
  fi
}

# --- En-tête ---
clear
log "${CYAN}${BOLD}"
log "╔══════════════════════════════════════════════════════════╗"
log "║         NEXTCLOUD AZURE — DÉPLOIEMENT AUTOMATISÉ         ║"
log "║              Université — Projet Académique               ║"
log "╚══════════════════════════════════════════════════════════╝"
log "${RESET}"
log_info "Démarré le : $(date '+%Y-%m-%d à %H:%M:%S')"
log_info "Log : $LOG_FILE"

# --- 1. Vérification du fichier .env ---
log_section "ÉTAPE 0 — Vérifications préliminaires"

ENV_FILE="${SCRIPT_DIR}/.env"
if [[ ! -f "$ENV_FILE" ]]; then
  log_error "Fichier .env introuvable !"
  log_error "Créez-le : cp .env.example .env && nano .env"
  exit 1
fi
log_success "Fichier .env trouvé."
# shellcheck disable=SC1090
source "$ENV_FILE"

# Vérifier les variables critiques
REQUIRED_VARS=(
  AZURE_SUBSCRIPTION_ID RESOURCE_GROUP VM_NAME
  NEXTCLOUD_DB_PASS NEXTCLOUD_ADMIN_PASS
  NEXTCLOUD_DOMAIN LETSENCRYPT_EMAIL
)
for var in "${REQUIRED_VARS[@]}"; do
  val="${!var:-}"
  if [[ -z "$val" ]]; then
    log_error "Variable '$var' vide dans .env — remplissez-la avant de continuer."
    exit 1
  fi
done
log_success "Toutes les variables obligatoires sont définies."

# --- 2. Vérification Azure CLI ---
if ! command -v az &>/dev/null; then
  log_error "Azure CLI non installé."
  log_error "Instructions : https://docs.microsoft.com/fr-fr/cli/azure/install-azure-cli"
  exit 1
fi

AZ_VERSION=$(az version --query '"azure-cli"' -o tsv 2>/dev/null || echo "0.0.0")
log_success "Azure CLI version : $AZ_VERSION"

if ! az account show &>/dev/null; then
  log_error "Non connecté à Azure. Lancez : az login"
  exit 1
fi

ACCOUNT_NAME=$(az account show --query name -o tsv)
SUBSCRIPTION=$(az account show --query id -o tsv)
log_success "Compte Azure : $ACCOUNT_NAME ($SUBSCRIPTION)"

# Définir la souscription
az account set --subscription "$AZURE_SUBSCRIPTION_ID" 2>/dev/null || \
  log_warn "Impossible de définir la souscription — vérifiez AZURE_SUBSCRIPTION_ID"

# =============================================================================
# SECTION 01 — PROVISIONNEMENT AZURE (exécuté depuis la machine locale)
# =============================================================================
log_section "SECTION 01 — Provisionnement Azure (Azure CLI)"
log_warn "Ces scripts créent des ressources Azure (coûts potentiels)."
if ! confirm "Lancer le provisionnement Azure ?"; then
  log_warn "Section 01 ignorée par l'utilisateur."
else
  run_script "${SCRIPT_DIR}/01-azure-provisioning/01-create-resource-group.sh" "Resource Group"
  run_script "${SCRIPT_DIR}/01-azure-provisioning/02-create-network.sh"         "Réseau (VNet/Subnet/IP/NSG)"
  run_script "${SCRIPT_DIR}/01-azure-provisioning/03-create-vm.sh"              "Machine Virtuelle"
  run_script "${SCRIPT_DIR}/01-azure-provisioning/04-attach-data-disk.sh"       "Disque de données"
  run_script "${SCRIPT_DIR}/01-azure-provisioning/05-configure-nsg.sh"          "Règles NSG"
  log_success "Infrastructure Azure provisionnée."
fi

# Récupérer l'IP publique pour les sections suivantes
PUBLIC_IP=$(az network public-ip show \
  --name "${PUBLIC_IP_NAME:-pip-nextcloud}" \
  --resource-group "$RESOURCE_GROUP" \
  --query ipAddress -o tsv 2>/dev/null || echo "INCONNUE")
log_info "IP publique de la VM : $PUBLIC_IP"

# =============================================================================
# SECTIONS 02-05 — À EXÉCUTER SUR LA VM (via SSH)
# =============================================================================
log_section "SECTIONS 02-05 — Configuration sur la VM"
log_warn "Les sections suivantes (02-05) doivent être exécutées sur la VM Ubuntu."
log_info ""
log_info "  Connexion SSH : ssh ${ADMIN_USERNAME:-azureuser}@${PUBLIC_IP}"
log_info ""
log_info "  Sur la VM, clonez ou copiez ce repo puis exécutez :"
log_info "    sudo bash 02-system-setup/01-update-system.sh"
log_info "    sudo bash 02-system-setup/02-mount-data-disk.sh"
log_info "    sudo bash 02-system-setup/03-install-lamp.sh"
log_info "    sudo bash 02-system-setup/04-configure-mariadb.sh"
log_info "    sudo bash 02-system-setup/05-configure-php.sh"
log_info "    sudo bash 02-system-setup/06-configure-redis.sh"
log_info "    sudo bash 03-nextcloud-install/01-download-nextcloud.sh"
log_info "    sudo bash 03-nextcloud-install/02-install-nextcloud.sh"
log_info "    sudo bash 03-nextcloud-install/03-configure-apache-vhost.sh"
log_info "    sudo bash 03-nextcloud-install/04-enable-https-letsencrypt.sh"
log_info "    sudo bash 03-nextcloud-install/05-post-install-tuning.sh"
log_info "    sudo bash 04-security/01-configure-ufw.sh"
log_info "    sudo bash 04-security/02-configure-fail2ban.sh"
log_info "    sudo bash 04-security/03-harden-ssh.sh"
log_info "    sudo bash 04-security/04-enable-2fa.sh"
log_info "    sudo bash 05-users-and-groups/create-groups.sh"
log_info "    sudo DEFAULT_USER_PASS='TempPass123!' bash 05-users-and-groups/create-users.sh"
log_info "    sudo bash 05-users-and-groups/set-quotas.sh"
log_info ""

# =============================================================================
# SECTION 06-07 — MONITORING ET BACKUP (depuis la machine locale)
# =============================================================================
log_section "SECTION 06 — Monitoring Azure"
if confirm "Configurer Azure Monitor et les alertes ?"; then
  run_script "${SCRIPT_DIR}/06-monitoring/install-azure-agent.sh"  "Azure Monitor Agent"
  run_script "${SCRIPT_DIR}/06-monitoring/enable-azure-monitor.sh" "Alertes Azure Monitor"
  log_success "Monitoring configuré."
else
  log_warn "Section monitoring ignorée."
fi

log_section "SECTION 07 — Sauvegarde Azure"
if confirm "Configurer Azure Backup Vault ?"; then
  run_script "${SCRIPT_DIR}/07-backup/configure-azure-backup.sh" "Azure Backup"
  log_success "Sauvegarde Azure configurée."
else
  log_warn "Section backup ignorée."
fi

# =============================================================================
# VÉRIFICATION FINALE
# =============================================================================
log_section "VÉRIFICATION FINALE"

log_info "Test de connectivité HTTPS..."
if curl -sI --max-time 15 "https://${NEXTCLOUD_DOMAIN}" 2>/dev/null | head -1 | grep -qE "200|301|302"; then
  log_success "Nextcloud accessible : https://${NEXTCLOUD_DOMAIN}"
else
  log_warn "Nextcloud pas encore accessible via HTTPS."
  log_warn "Vérifiez que la VM est démarrée et que les sections 02-05 ont été exécutées."
fi

# Durée totale
END_TIME=$(date +%s)
DURATION=$(( (END_TIME - START_TIME) / 60 ))
log ""
log "${GREEN}${BOLD}══════════════════════════════════════════════════════════${RESET}"
log "${GREEN}${BOLD}  DÉPLOIEMENT TERMINÉ en ${DURATION} minutes${RESET}"
log "${GREEN}${BOLD}  URL : https://${NEXTCLOUD_DOMAIN}${RESET}"
log "${GREEN}${BOLD}  Admin : ${NEXTCLOUD_ADMIN_USER}${RESET}"
log "${GREEN}${BOLD}  Log complet : ${LOG_FILE}${RESET}"
log "${GREEN}${BOLD}══════════════════════════════════════════════════════════${RESET}"
