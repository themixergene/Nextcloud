#!/usr/bin/env bash
# =============================================================================
# Nom : 01-create-resource-group.sh
# Rôle : Crée le Resource Group Azure pour l'ensemble du projet Nextcloud
# Prérequis : Azure CLI installé, az login effectué, .env rempli
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Création du Resource Group Azure"

# Vérification des variables obligatoires
require_var RESOURCE_GROUP
require_var AZURE_LOCATION
check_azure_login

# Vérifier si le Resource Group existe déjà (idempotence)
if az group show --name "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "Le Resource Group '$RESOURCE_GROUP' existe déjà — aucune action."
else
  log_info "Création du Resource Group '$RESOURCE_GROUP' dans '$AZURE_LOCATION'..."
  az group create \
    --name "$RESOURCE_GROUP" \
    --location "$AZURE_LOCATION" \
    --tags projet=nextcloud environnement=production createur=azure-cli \
    --output table
  log_success "Resource Group '$RESOURCE_GROUP' créé."
fi

# Vérification finale
log_info "Vérification :"
az group show --name "$RESOURCE_GROUP" --output table
log_success "Resource Group prêt."
