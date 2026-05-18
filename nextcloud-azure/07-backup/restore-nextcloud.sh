#!/usr/bin/env bash
# =============================================================================
# Nom : restore-nextcloud.sh
# Rôle : Restaure Nextcloud depuis une sauvegarde locale
# Usage : sudo ./restore-nextcloud.sh [chemin-vers-dossier-backup]
# Exemple : sudo ./restore-nextcloud.sh /backup/nextcloud/20240315-020000
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "RESTAURATION Nextcloud"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

require_var NEXTCLOUD_DB_NAME
require_var NEXTCLOUD_DB_USER
require_var NEXTCLOUD_DB_PASS
require_var DATA_MOUNT_POINT

NC_PATH="/var/www/nextcloud"
OCC="sudo -u www-data php ${NC_PATH}/occ"
BACKUP_BASE="${BACKUP_DIR:-/backup/nextcloud}"

# --- Sélection du dossier de backup ---
RESTORE_DIR="${1:-}"
if [[ -z "$RESTORE_DIR" ]]; then
  log_warn "Aucun répertoire de backup spécifié."
  log_info "Sauvegardes disponibles :"
  ls -1t "$BACKUP_BASE" 2>/dev/null | head -10 || log_warn "Aucune sauvegarde trouvée dans $BACKUP_BASE"
  echo ""
  echo -e "${YELLOW}Entrez le chemin complet du dossier de backup à restaurer :${RESET}"
  read -r RESTORE_DIR
fi

if [[ ! -d "$RESTORE_DIR" ]]; then
  log_error "Dossier de backup introuvable : $RESTORE_DIR"
  exit 1
fi

# --- Afficher le manifeste ---
MANIFEST="${RESTORE_DIR}/MANIFEST.txt"
if [[ -f "$MANIFEST" ]]; then
  log_info "Manifeste de la sauvegarde :"
  cat "$MANIFEST"
  echo ""
fi

# --- Confirmation obligatoire ---
log_error "ATTENTION : Cette opération va ÉCRASER l'installation Nextcloud actuelle."
if ! confirm "Confirmer la restauration depuis $RESTORE_DIR ?"; then
  log_info "Restauration annulée."
  exit 0
fi

# Trouver les fichiers d'archive
DB_DUMP=$(ls "${RESTORE_DIR}"/db-*.sql.gz 2>/dev/null | head -1 || true)
APP_ARCHIVE=$(ls "${RESTORE_DIR}"/nextcloud-app-*.tar.gz 2>/dev/null | head -1 || true)
DATA_ARCHIVE=$(ls "${RESTORE_DIR}"/nextcloud-data-*.tar.gz 2>/dev/null | head -1 || true)

[[ -z "$DB_DUMP" ]]     && { log_error "Dump DB introuvable dans $RESTORE_DIR"; exit 1; }
[[ -z "$APP_ARCHIVE" ]] && { log_error "Archive app introuvable dans $RESTORE_DIR"; exit 1; }
[[ -z "$DATA_ARCHIVE" ]] && { log_error "Archive données introuvable dans $RESTORE_DIR"; exit 1; }

# --- 1. Activer le mode maintenance ---
log_info "Activation du mode maintenance..."
$OCC maintenance:mode --on 2>/dev/null || true

# --- 2. Restauration de la base de données ---
log_info "Restauration de la base '$NEXTCLOUD_DB_NAME'..."
mariadb -u root <<SQL
  DROP DATABASE IF EXISTS \`${NEXTCLOUD_DB_NAME}\`;
  CREATE DATABASE \`${NEXTCLOUD_DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
  GRANT ALL PRIVILEGES ON \`${NEXTCLOUD_DB_NAME}\`.* TO '${NEXTCLOUD_DB_USER}'@'localhost';
  FLUSH PRIVILEGES;
SQL
zcat "$DB_DUMP" | mariadb -u root "$NEXTCLOUD_DB_NAME"
log_success "Base de données restaurée depuis $DB_DUMP"

# --- 3. Restauration des fichiers application ---
log_info "Restauration des fichiers Nextcloud..."
rm -rf "$NC_PATH"
tar -xzf "$APP_ARCHIVE" -C "$(dirname "$NC_PATH")"
chown -R www-data:www-data "$NC_PATH"
log_success "Fichiers app restaurés."

# --- 4. Restauration des données utilisateurs ---
log_info "Restauration des données utilisateurs..."
rm -rf "$DATA_MOUNT_POINT"
mkdir -p "$DATA_MOUNT_POINT"
tar -xzf "$DATA_ARCHIVE" -C "$(dirname "$DATA_MOUNT_POINT")"
chown -R www-data:www-data "$DATA_MOUNT_POINT"
chmod 750 "$DATA_MOUNT_POINT"
log_success "Données utilisateurs restaurées."

# --- 5. Remise à jour des fichiers ---
log_info "Mise à jour des permissions et scan des fichiers..."
$OCC maintenance:mode --off
$OCC files:scan --all --quiet
$OCC maintenance:repair --include-expensive

log_success "Restauration terminée avec succès."
log_info "Vérifiez l'accès sur https://${NEXTCLOUD_DOMAIN:-votre-domaine}"
