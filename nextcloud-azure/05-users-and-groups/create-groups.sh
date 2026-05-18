#!/usr/bin/env bash
# =============================================================================
# Nom : create-groups.sh
# Rôle : Crée les groupes Nextcloud pour l'organisation académique
# Prérequis : Nextcloud installé et opérationnel
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Création des groupes Nextcloud"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

NC_PATH="/var/www/nextcloud"
OCC="sudo -u www-data php ${NC_PATH}/occ"

# Définition des groupes à créer
GROUPES=(
  "administrateurs"
  "enseignants"
  "etudiants-master2"
  "etudiants-licence3"
)

for groupe in "${GROUPES[@]}"; do
  # Vérifier si le groupe existe déjà (idempotence)
  if $OCC group:list 2>/dev/null | grep -q "  - ${groupe}:"; then
    log_warn "Groupe '$groupe' existe déjà — ignoré."
  else
    log_info "Création du groupe '$groupe'..."
    $OCC group:add "$groupe"
    log_success "Groupe '$groupe' créé."
  fi
done

# --- Vérification ---
log_info "Groupes Nextcloud existants :"
$OCC group:list

log_success "Tous les groupes académiques créés."
