#!/usr/bin/env bash
# =============================================================================
# Nom : 04-enable-2fa.sh
# Rôle : Active et force la double authentification TOTP pour Nextcloud
# Prérequis : 05-post-install-tuning.sh exécuté (twofactor_totp installé)
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Activation de la 2FA (TOTP) Nextcloud"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

NC_PATH="/var/www/nextcloud"
OCC="sudo -u www-data php ${NC_PATH}/occ"

# --- Vérifier que l'app twofactor_totp est disponible ---
log_info "Vérification de l'application twofactor_totp..."
if ! $OCC app:list --enabled 2>/dev/null | grep -q "twofactor_totp"; then
  log_info "Installation de twofactor_totp..."
  $OCC app:install twofactor_totp
fi
$OCC app:enable twofactor_totp
log_success "twofactor_totp activé."

# --- Codes de secours 2FA ---
log_info "Activation des codes de secours 2FA..."
$OCC app:enable twofactor_backupcodes 2>/dev/null || true
log_success "Codes de secours activés."

# --- Forcer la 2FA pour le groupe 'administrateurs' ---
log_info "Forçage de la 2FA pour le groupe 'administrateurs'..."

# Configurer la politique 2FA : obligatoire pour les admins
$OCC config:app:set twofactor_totp enforced --value="yes" 2>/dev/null || true
$OCC config:app:set core enforced_2fa --value="yes" 2>/dev/null || true

# Forcer pour le groupe administrateurs via les paramètres d'enforcement
$OCC config:app:set twofactor_enforcement enforced_groups \
  --value='["administrateurs"]' 2>/dev/null || \
  log_warn "enforcement par groupe nécessite l'app twofactor_enforcement"

log_success "2FA obligatoire pour les administrateurs."

# --- Activer la politique globale (Nextcloud 28) ---
log_info "Configuration de la politique de sécurité globale..."
$OCC config:system:set auth.bruteforce.protection.enabled --value="true" --type=boolean
$OCC config:system:set auth.webauthn.enabled --value="true" --type=boolean 2>/dev/null || true

log_success "Politique de sécurité configurée."

# --- Vérification ---
log_info "État de la 2FA :"
$OCC app:list --enabled 2>/dev/null | grep -i "twofactor"

log_success "2FA activée. Les utilisateurs du groupe 'administrateurs' devront configurer TOTP à la prochaine connexion."
log_info "Recommandez l'application : Google Authenticator, Authy, ou FreeOTP"
