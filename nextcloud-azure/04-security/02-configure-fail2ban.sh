#!/usr/bin/env bash
# =============================================================================
# Nom : 02-configure-fail2ban.sh
# Rôle : Installe et configure Fail2ban avec les filtres SSH et Nextcloud
# Prérequis : Nextcloud installé, logs Nextcloud configurés dans DATA_MOUNT_POINT
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration de Fail2ban"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

SCRIPT_DIR="$(dirname "$0")"

# --- Installation de Fail2ban ---
log_info "Installation de Fail2ban..."
apt-get install -y -qq fail2ban
log_success "Fail2ban installé."

# --- Copie des fichiers de configuration ---
log_info "Copie de jail.local dans /etc/fail2ban/jail.d/..."
cp -f "${SCRIPT_DIR}/jail.local" /etc/fail2ban/jail.d/nextcloud-jail.local
log_success "jail.local copié."

log_info "Copie du filtre Nextcloud dans /etc/fail2ban/filter.d/..."
cp -f "${SCRIPT_DIR}/nextcloud-filter.conf" /etc/fail2ban/filter.d/nextcloud.conf
log_success "Filtre Nextcloud copié."

# --- Activer la journalisation Nextcloud dans le bon fichier ---
log_info "Configuration du chemin de log Nextcloud dans le filtre..."
NC_LOG="${DATA_MOUNT_POINT:-/var/nextcloud_data}/nextcloud.log"
# Mettre à jour le logpath si différent de la valeur par défaut
sed -i "s|logpath  = .*|logpath  = ${NC_LOG}|" /etc/fail2ban/jail.d/nextcloud-jail.local || true

# --- Activer la sortie de log Nextcloud au format JSON ---
OCC="sudo -u www-data php /var/www/nextcloud/occ"
if [[ -f "/var/www/nextcloud/occ" ]]; then
  $OCC config:system:set log_type --value="file"
  $OCC config:system:set logfile  --value="$NC_LOG"
  $OCC config:system:set loglevel --value="2" --type=integer
  log_success "Logging Nextcloud configuré vers $NC_LOG"
fi

# --- Activation et démarrage de Fail2ban ---
log_info "Activation et démarrage de Fail2ban..."
systemctl enable fail2ban --quiet
systemctl restart fail2ban

# Attendre que Fail2ban démarre
sleep 2

# --- Vérification ---
log_info "État des jails Fail2ban :"
fail2ban-client status 2>/dev/null || log_warn "fail2ban-client non disponible immédiatement"

if fail2ban-client status sshd &>/dev/null; then
  log_success "Jail sshd active."
fi
if fail2ban-client status nextcloud &>/dev/null; then
  log_success "Jail nextcloud active."
else
  log_warn "Jail nextcloud pas encore active (normal si le log n'existe pas encore)"
fi

log_success "Fail2ban configuré et opérationnel."
