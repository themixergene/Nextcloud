#!/usr/bin/env bash
# =============================================================================
# Nom : create-users.sh
# Rôle : Crée les utilisateurs Nextcloud depuis users.csv et les affecte aux groupes
# Prérequis : create-groups.sh exécuté
# Usage : sudo DEFAULT_USER_PASS="MotDePasseTemp123!" ./create-users.sh
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Création des utilisateurs Nextcloud"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

NC_PATH="/var/www/nextcloud"
OCC="sudo -u www-data php ${NC_PATH}/occ"
CSV_FILE="$(dirname "$0")/users.csv"

# Mot de passe temporaire pour tous les nouveaux utilisateurs
DEFAULT_PASS="${DEFAULT_USER_PASS:-}"
if [[ -z "$DEFAULT_PASS" ]]; then
  log_error "Variable DEFAULT_USER_PASS non définie."
  log_error "Lancez : sudo DEFAULT_USER_PASS='MotDePasse123!' ./create-users.sh"
  exit 1
fi

if [[ ! -f "$CSV_FILE" ]]; then
  log_error "Fichier CSV introuvable : $CSV_FILE"
  exit 1
fi

# Lire le CSV ligne par ligne (ignorer l'en-tête)
CREATED=0
SKIPPED=0
line_num=0

while IFS=',' read -r username displayname group quota; do
  line_num=$((line_num + 1))
  # Ignorer la ligne d'en-tête
  [[ "$username" == "username" ]] && continue
  # Ignorer les lignes vides
  [[ -z "$username" ]] && continue

  log_info "Traitement : $username ($displayname) → groupe=$group, quota=$quota"

  # Vérifier si l'utilisateur existe déjà
  if $OCC user:list 2>/dev/null | grep -q "  - ${username}:"; then
    log_warn "Utilisateur '$username' existe déjà — ignoré."
    SKIPPED=$((SKIPPED + 1))
    continue
  fi

  # Créer l'utilisateur avec OC_PASS (méthode recommandée pour éviter l'historique shell)
  if OC_PASS="$DEFAULT_PASS" sudo -u www-data php "${NC_PATH}/occ" user:add \
       --display-name="$displayname" \
       --group="$group" \
       --password-from-env \
       "$username" 2>/dev/null; then
    log_success "Utilisateur '$username' créé."
    CREATED=$((CREATED + 1))
  else
    log_error "Échec de la création de '$username'."
  fi

done < "$CSV_FILE"

# --- Vérification ---
log_info "Résumé : $CREATED créé(s), $SKIPPED ignoré(s)."
log_info "Liste des utilisateurs :"
$OCC user:list

log_success "Création des utilisateurs terminée."
log_warn "Les utilisateurs doivent changer leur mot de passe à la première connexion."
log_warn "Activez 'Forcer le changement de mot de passe' dans les paramètres admin."
