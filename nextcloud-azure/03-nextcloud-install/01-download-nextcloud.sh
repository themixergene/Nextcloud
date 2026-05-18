#!/usr/bin/env bash
# =============================================================================
# Nom : 01-download-nextcloud.sh
# Rôle : Télécharge, vérifie et extrait les sources Nextcloud 28
# Prérequis : 02-system-setup terminé
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Téléchargement de Nextcloud ${NEXTCLOUD_VERSION}"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

require_var NEXTCLOUD_VERSION

NC_VERSION="${NEXTCLOUD_VERSION}"
NC_ARCHIVE="nextcloud-${NC_VERSION}.tar.bz2"
NC_URL="https://download.nextcloud.com/server/releases/${NC_ARCHIVE}"
NC_SHA_URL="${NC_URL}.sha256"
NC_TMP="/tmp/nextcloud-download"
NC_DEST="/var/www/nextcloud"

# Idempotence : si Nextcloud est déjà installé, ne pas réinstaller
if [[ -f "${NC_DEST}/occ" ]]; then
  INSTALLED_VERSION=$(sudo -u www-data php "${NC_DEST}/occ" --version 2>/dev/null | grep -oP '\d+\.\d+\.\d+' || echo "inconnue")
  log_warn "Nextcloud déjà installé (version : $INSTALLED_VERSION) dans $NC_DEST"
  log_warn "Supprimez manuellement $NC_DEST si vous souhaitez réinstaller."
  exit 0
fi

mkdir -p "$NC_TMP"
cd "$NC_TMP"

# --- Téléchargement de l'archive ---
log_info "Téléchargement de $NC_ARCHIVE..."
if [[ -f "$NC_ARCHIVE" ]]; then
  log_warn "Archive déjà présente — téléchargement ignoré."
else
  wget -q --show-progress "$NC_URL" -O "$NC_ARCHIVE"
  log_success "Archive téléchargée."
fi

# --- Téléchargement et vérification du SHA256 ---
log_info "Vérification de l'intégrité (SHA256)..."
wget -q "$NC_SHA_URL" -O "${NC_ARCHIVE}.sha256"
sha256sum --check "${NC_ARCHIVE}.sha256"
log_success "Intégrité vérifiée."

# --- Extraction ---
log_info "Extraction dans $NC_DEST..."
mkdir -p "$NC_DEST"
tar -xjf "$NC_ARCHIVE" --strip-components=1 -C "$NC_DEST"
log_success "Extraction terminée."

# --- Permissions ---
log_info "Application des permissions www-data..."
chown -R www-data:www-data "$NC_DEST"
find "$NC_DEST" -type f -exec chmod 640 {} \;
find "$NC_DEST" -type d -exec chmod 750 {} \;
chmod +x "$NC_DEST/occ"
log_success "Permissions appliquées."

# --- Nettoyage ---
rm -rf "$NC_TMP"
log_info "Fichiers temporaires supprimés."

log_success "Nextcloud ${NC_VERSION} prêt dans $NC_DEST"
