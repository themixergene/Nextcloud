#!/usr/bin/env bash
# =============================================================================
# Nom : 05-post-install-tuning.sh
# Rôle : Optimisation post-installation : Redis, trusted domains, cron, apps
# Prérequis : 02-install-nextcloud.sh, 04-enable-https-letsencrypt.sh exécutés
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Optimisation post-installation Nextcloud"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

require_var NEXTCLOUD_DOMAIN

NC_PATH="/var/www/nextcloud"
OCC="sudo -u www-data php ${NC_PATH}/occ"
REDIS_SOCKET="/var/run/redis/redis-server.sock"

# --- Trusted domains ---
log_info "Configuration des domaines de confiance..."
$OCC config:system:set trusted_domains 0 --value="localhost"
$OCC config:system:set trusted_domains 1 --value="$NEXTCLOUD_DOMAIN"
$OCC config:system:set overwrite.cli.url --value="https://${NEXTCLOUD_DOMAIN}"
$OCC config:system:set overwriteprotocol --value="https"
log_success "Trusted domains configurés."

# --- Redis comme cache local et verrou distribué ---
log_info "Configuration de Redis comme cache mémoire..."
$OCC config:system:set memcache.local  --value='\OC\Memcache\APCu'
$OCC config:system:set memcache.locking --value='\OC\Memcache\Redis'
$OCC config:system:set redis host --value="$REDIS_SOCKET"
$OCC config:system:set redis port --value="0" --type=integer
$OCC config:system:set redis timeout --value="1.5" --type=float
log_success "Redis configuré comme cache et verrou."

# --- Paramètres système recommandés ---
log_info "Application des paramètres systèmes recommandés..."
$OCC config:system:set default_phone_region --value="FR"
$OCC config:system:set default_language     --value="fr"
$OCC config:system:set default_locale       --value="fr_FR"
$OCC config:system:set knowledgebaseenabled --value="false" --type=boolean
$OCC config:system:set enable_previews      --value="true" --type=boolean
$OCC config:system:set preview_max_x        --value="2048" --type=integer
$OCC config:system:set preview_max_y        --value="2048" --type=integer
log_success "Paramètres systèmes appliqués."

# --- Configuration du cron job Nextcloud ---
log_info "Configuration du cron Nextcloud (exécution toutes les minutes)..."
cat > /etc/cron.d/nextcloud <<'EOF'
# Tâches de fond Nextcloud — ne pas modifier
* * * * * www-data php -f /var/www/nextcloud/cron.php > /dev/null 2>&1
EOF
chmod 0644 /etc/cron.d/nextcloud
# Passer le mode background jobs à cron
$OCC background:cron
log_success "Cron Nextcloud configuré."

# --- Désactiver le mode maintenance ---
log_info "Désactivation du mode maintenance..."
$OCC maintenance:mode --off
log_success "Mode maintenance désactivé."

# --- Activation des apps recommandées ---
log_info "Installation et activation des applications recommandées..."

# twofactor_totp — 2FA par code TOTP
$OCC app:install twofactor_totp 2>/dev/null || true
$OCC app:enable twofactor_totp

# twofactor_backupcodes — codes de secours 2FA
$OCC app:enable twofactor_backupcodes 2>/dev/null || true

# admin_audit — journalisation des actions admin
$OCC app:enable admin_audit 2>/dev/null || true

# calendar + contacts (apps optionnelles)
# $OCC app:install calendar 2>/dev/null || true
# $OCC app:install contacts 2>/dev/null || true

log_success "Applications activées."

# --- Scan initial des fichiers ---
log_info "Scan initial des fichiers..."
$OCC files:scan --all --quiet
log_success "Scan des fichiers terminé."

# --- Vérification finale ---
log_info "État final de Nextcloud :"
$OCC status
$OCC app:list --enabled

log_success "Nextcloud entièrement configuré et opérationnel."
log_success "Accès : https://${NEXTCLOUD_DOMAIN}"
