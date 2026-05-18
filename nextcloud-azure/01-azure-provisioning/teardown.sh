#!/usr/bin/env bash
# =============================================================================
# Nom : teardown.sh
# Rôle : Supprime TOUS les ressources Azure du projet (IRRÉVERSIBLE)
# ATTENTION : Cette action détruit toutes les données. Utilisez avec précaution.
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "TEARDOWN — Suppression du Resource Group Azure"

require_var RESOURCE_GROUP
check_azure_login

log_error "ATTENTION : Vous êtes sur le point de supprimer le Resource Group '$RESOURCE_GROUP'"
log_error "Cela inclut : la VM, les disques, le réseau, les sauvegardes, TOUT."
echo ""
log_warn "Ressources actuelles dans '$RESOURCE_GROUP' :"
az resource list \
  --resource-group "$RESOURCE_GROUP" \
  --query "[].{Type:type, Nom:name}" \
  --output table 2>/dev/null || log_warn "(Resource group vide ou inexistant)"

echo ""
if ! confirm "Êtes-vous ABSOLUMENT SÛR de vouloir tout supprimer ?"; then
  log_info "Annulé. Aucune ressource supprimée."
  exit 0
fi

echo ""
echo -e "${RED}Dernière chance. Tapez exactement le nom du Resource Group pour confirmer :${RESET}"
read -r confirmation

if [[ "$confirmation" != "$RESOURCE_GROUP" ]]; then
  log_error "Nom incorrect. Opération annulée."
  exit 1
fi

log_warn "Suppression en cours (asynchrone, peut prendre plusieurs minutes)..."
az group delete \
  --name "$RESOURCE_GROUP" \
  --yes \
  --no-wait

log_success "Suppression lancée pour le Resource Group '$RESOURCE_GROUP'."
log_info "Suivez l'avancement avec : az group show --name '$RESOURCE_GROUP'"
