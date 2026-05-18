#!/usr/bin/env bash
# =============================================================================
# Nom : 02-install-nextcloud.sh
# Rôle : Installe Nextcloud via occ maintenance:install (non-interactif)
# Prérequis : 01-download-nextcloud.sh, MariaDB et Apache configurés
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Installation de Nextcloud via occ"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

require_var NEXTCLOUD_DB_NAME
require_var NEXTCLOUD_DB_USER
require_var NEXTCLOUD_DB_PASS
require_var NEXTCLOUD_ADMIN_USER
require_var NEXTCLOUD_ADMIN_PASS
require_var DATA_MOUNT_POINT

NC_PATH="/var/www/nextcloud"
OCC="sudo -u www-data php ${NC_PATH}/occ"

# Vérifier que Nextcloud n'est pas déjà installé
if sudo -u www-data php "${NC_PATH}/occ" status 2>/dev/null | grep -q "installed: true"; then
  log_warn "Nextcloud est déjà installé. Passez directement à l'étape 03."
  $OCC status
  exit 0
fi

# --- Vérifier que le répertoire de données existe ---
if [[ ! -d "${DATA_MOUNT_POINT}" ]]; then
  log_info "Création du répertoire de données : $DATA_MOUNT_POINT"
  mkdir -p "$DATA_MOUNT_POINT"
  chown www-data:www-data "$DATA_MOUNT_POINT"
  chmod 750 "$DATA_MOUNT_POINT"
fi

# --- Installation via occ ---
log_info "Lancement de occ maintenance:install..."
log_warn "Cette opération peut prendre 2-3 minutes..."

sudo -u www-data php "${NC_PATH}/occ" maintenance:install \
  --database            "mysql" \
  --database-host       "localhost" \
  --database-name       "${NEXTCLOUD_DB_NAME}" \
  --database-user       "${NEXTCLOUD_DB_USER}" \
  --database-pass       "${NEXTCLOUD_DB_PASS}" \
  --admin-user          "${NEXTCLOUD_ADMIN_USER}" \
  --admin-pass          "${NEXTCLOUD_ADMIN_PASS}" \
  --data-dir            "${DATA_MOUNT_POINT}" \
  --no-interaction

log_success "Nextcloud installé avec succès."

# --- Vérification de l'état ---
log_info "État de Nextcloud :"
$OCC status

log_success "Installation Nextcloud terminée. Continuez avec 03-configure-apache-vhost.sh"
