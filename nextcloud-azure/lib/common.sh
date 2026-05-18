#!/usr/bin/env bash
# =============================================================================
# Nom : lib/common.sh
# Rôle : Fonctions utilitaires partagées par tous les scripts du projet
# Usage : source "$(dirname "$0")/../lib/common.sh"
# =============================================================================

# --- Couleurs ANSI ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

# --- Fonctions de log ---
log_info()    { echo -e "${BLUE}[INFO]${RESET}  $*"; }
log_success() { echo -e "${GREEN}[✓]${RESET}    $*"; }
log_warn()    { echo -e "${YELLOW}[⚠]${RESET}    $*"; }
log_error()   { echo -e "${RED}[✗]${RESET}    $*" >&2; }
log_section() {
  echo ""
  echo -e "${CYAN}${BOLD}══════════════════════════════════════════════════${RESET}"
  echo -e "${CYAN}${BOLD}  $*${RESET}"
  echo -e "${CYAN}${BOLD}══════════════════════════════════════════════════${RESET}"
  echo ""
}

# --- Vérification d'une variable obligatoire ---
require_var() {
  local var_name="$1"
  local var_value="${!var_name:-}"
  if [[ -z "$var_value" ]]; then
    log_error "La variable '$var_name' est vide ou non définie dans .env"
    log_error "Éditez votre fichier .env et relancez le script."
    exit 1
  fi
}

# --- Vérification de la présence d'un binaire ---
require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" &>/dev/null; then
    log_error "Commande '$cmd' introuvable. Installez-la avant de continuer."
    exit 1
  fi
}

# --- Demande de confirmation interactive ---
confirm() {
  local message="${1:-Continuer ?}"
  echo -e "${YELLOW}${message} [o/N]${RESET}"
  read -r answer
  [[ "$answer" =~ ^[oOyY]$ ]]
}

# --- Chargement du .env depuis la racine du projet ---
load_env() {
  local env_file
  # Remonte jusqu'à 4 niveaux pour trouver .env
  for i in 1 2 3 4; do
    env_file="$(realpath "$(dirname "$0")$(printf '/..' '%.0s' $(seq 1 $i))")/.env"
    if [[ -f "$env_file" ]]; then
      # shellcheck disable=SC1090
      source "$env_file"
      log_info "Fichier .env chargé depuis : $env_file"
      return 0
    fi
  done
  log_error "Fichier .env introuvable. Créez-le depuis .env.example"
  exit 1
}

# --- Vérification connexion Azure CLI ---
check_azure_login() {
  if ! az account show &>/dev/null; then
    log_error "Non connecté à Azure CLI. Lancez : az login"
    exit 1
  fi
  local account
  account=$(az account show --query name -o tsv)
  log_info "Connecté au compte Azure : $account"
}
