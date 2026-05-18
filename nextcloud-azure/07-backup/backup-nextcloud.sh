#!/usr/bin/env bash
# =============================================================================
# Nom : backup-nextcloud.sh
# Rôle : Sauvegarde complète Nextcloud (DB + fichiers app + données utilisateurs)
# Prérequis : Nextcloud installé, répertoire /backup/nextcloud accessible
# Usage : sudo ./backup-nextcloud.sh (ou via cron)
# =============================================================================
set -euo pipefail

# Chargement de la configuration (chemin adapté selon exécution cron vs interactif)
ENV_FILE="/opt/nextcloud-azure/.env"
if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$ENV_FILE"
elif [[ -f "$(dirname "$0")/../.env" ]]; then
  source "$(dirname "$0")/../.env"
fi

# --- Variables ---
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
BACKUP_DIR="${BACKUP_DIR:-/backup/nextcloud}"
NC_PATH="/var/www/nextcloud"
NC_DATA="${DATA_MOUNT_POINT:-/var/nextcloud_data}"
NC_DB="${NEXTCLOUD_DB_NAME:-nextcloud}"
LOG_FILE="/var/log/nextcloud-backup.log"
RETENTION_DAYS=7

OCC="sudo -u www-data php ${NC_PATH}/occ"

# --- Fonctions de log (inline car common.sh peut ne pas être accessible depuis cron) ---
log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"; }
log_ok()   { log "[OK]    $*"; }
log_warn() { log "[WARN]  $*"; }
log_err()  { log "[ERROR] $*"; }

log "════════════════════════════════════════════"
log "  BACKUP NEXTCLOUD démarré — $TIMESTAMP"
log "════════════════════════════════════════════"

# --- Vérifications préliminaires ---
if [[ $EUID -ne 0 ]]; then
  log_err "Doit être exécuté en root."
  exit 1
fi

mkdir -p "$BACKUP_DIR"
BACKUP_SUBDIR="${BACKUP_DIR}/${TIMESTAMP}"
mkdir -p "$BACKUP_SUBDIR"

# --- 1. Activation du mode maintenance ---
log "Activation du mode maintenance Nextcloud..."
$OCC maintenance:mode --on
log_ok "Mode maintenance activé."

# Trap pour désactiver le mode maintenance même en cas d'erreur
trap '
  log "Désactivation du mode maintenance (trap)..."
  $OCC maintenance:mode --off 2>/dev/null || true
  log_warn "Mode maintenance désactivé via trap."
' ERR EXIT

# --- 2. Dump de la base de données MariaDB ---
log "Sauvegarde de la base de données '$NC_DB'..."
DB_DUMP="${BACKUP_SUBDIR}/db-${TIMESTAMP}.sql"
mysqldump \
  --single-transaction \
  --quick \
  --lock-tables=false \
  --events \
  --routines \
  --triggers \
  "$NC_DB" > "$DB_DUMP"

gzip -f "$DB_DUMP"
log_ok "Base de données sauvegardée : ${DB_DUMP}.gz ($(du -sh "${DB_DUMP}.gz" | cut -f1))"

# --- 3. Archive des fichiers Nextcloud (application + configuration) ---
log "Sauvegarde des fichiers Nextcloud (${NC_PATH})..."
APP_ARCHIVE="${BACKUP_SUBDIR}/nextcloud-app-${TIMESTAMP}.tar.gz"
tar -czf "$APP_ARCHIVE" \
  --exclude="${NC_PATH}/data" \
  --exclude="${NC_PATH}/.git" \
  -C "$(dirname "$NC_PATH")" \
  "$(basename "$NC_PATH")"
log_ok "Fichiers app sauvegardés : $APP_ARCHIVE ($(du -sh "$APP_ARCHIVE" | cut -f1))"

# --- 4. Archive des données utilisateurs ---
log "Sauvegarde des données utilisateurs (${NC_DATA})..."
DATA_ARCHIVE="${BACKUP_SUBDIR}/nextcloud-data-${TIMESTAMP}.tar.gz"
tar -czf "$DATA_ARCHIVE" \
  --exclude="${NC_DATA}/cache" \
  --exclude="${NC_DATA}/tmp" \
  -C "$(dirname "$NC_DATA")" \
  "$(basename "$NC_DATA")"
log_ok "Données utilisateurs sauvegardées : $DATA_ARCHIVE ($(du -sh "$DATA_ARCHIVE" | cut -f1))"

# --- 5. Fichier manifeste ---
MANIFEST="${BACKUP_SUBDIR}/MANIFEST.txt"
cat > "$MANIFEST" <<EOF
Backup Nextcloud — $TIMESTAMP
================================
DB dump    : ${DB_DUMP}.gz
App files  : $APP_ARCHIVE
User data  : $DATA_ARCHIVE
NC version : $(sudo -u www-data php ${NC_PATH}/occ status 2>/dev/null | grep version | awk '{print $NF}' || echo 'N/A')
Hostname   : $(hostname)
Taille tot.: $(du -sh "$BACKUP_SUBDIR" | cut -f1)
EOF
log_ok "Manifeste créé : $MANIFEST"

# --- 6. Rotation : suppression des sauvegardes de plus de 7 jours ---
log "Rotation des anciennes sauvegardes (rétention : ${RETENTION_DAYS} jours)..."
DELETED=0
while IFS= read -r -d '' old_dir; do
  rm -rf "$old_dir"
  log_warn "Sauvegarde supprimée (>7j) : $old_dir"
  DELETED=$((DELETED + 1))
done < <(find "$BACKUP_DIR" -maxdepth 1 -type d -mtime "+${RETENTION_DAYS}" -print0 2>/dev/null || true)
log_ok "Rotation terminée ($DELETED ancienne(s) sauvegarde(s) supprimée(s))."

# --- 7. Désactivation du mode maintenance (via trap aussi) ---
trap - ERR EXIT
$OCC maintenance:mode --off
log_ok "Mode maintenance désactivé."

# --- Résumé ---
TOTAL_SIZE=$(du -sh "$BACKUP_SUBDIR" | cut -f1)
log "════════════════════════════════════════════"
log_ok "BACKUP TERMINÉ avec succès."
log "  Répertoire : $BACKUP_SUBDIR"
log "  Taille totale : $TOTAL_SIZE"
log "════════════════════════════════════════════"
