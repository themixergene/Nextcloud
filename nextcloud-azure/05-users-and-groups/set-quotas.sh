#!/usr/bin/env bash
# =============================================================================
# Nom : set-quotas.sh
# Rôle : Applique les quotas de stockage pour chaque utilisateur depuis users.csv
# Prérequis : create-users.sh exécuté
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration des quotas utilisateurs"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

NC_PATH="/var/www/nextcloud"
OCC="sudo -u www-data php ${NC_PATH}/occ"
CSV_FILE="$(dirname "$0")/users.csv"

if [[ ! -f "$CSV_FILE" ]]; then
  log_error "Fichier CSV introuvable : $CSV_FILE"
  exit 1
fi

APPLIED=0
ERRORS=0

while IFS=',' read -r username displayname group quota; do
  # Ignorer l'en-tête et les lignes vides
  [[ "$username" == "username" || -z "$username" ]] && continue

  log_info "Quota pour $username : $quota"

  # Appliquer le quota via occ
  if $OCC user:setting "$username" files quota "$quota" 2>/dev/null; then
    log_success "Quota '$quota' appliqué à '$username'."
    APPLIED=$((APPLIED + 1))
  else
    log_error "Échec de l'application du quota pour '$username'."
    ERRORS=$((ERRORS + 1))
  fi

done < "$CSV_FILE"

# --- Quotas par défaut pour les groupes ---
log_info "Application des quotas par défaut par groupe..."
# Nextcloud ne supporte pas les quotas par groupe nativement,
# mais on peut définir le quota par défaut via les paramètres admin
$OCC config:app:set files default_quota --value="10 GB" 2>/dev/null || true

# --- Vérification ---
log_info "Résumé : $APPLIED quota(s) appliqué(s), $ERRORS erreur(s)."
log_info "Vérification des quotas :"
while IFS=',' read -r username displayname group quota; do
  [[ "$username" == "username" || -z "$username" ]] && continue
  current_quota=$($OCC user:setting "$username" files quota 2>/dev/null || echo "N/A")
  echo "  $username : $current_quota"
done < "$CSV_FILE"

log_success "Quotas configurés."
