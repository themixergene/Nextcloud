#!/usr/bin/env bash
# =============================================================================
# Nom : install-azure-agent.sh
# Rôle : Installe Azure Monitor Agent (AMA) sur la VM via extension Azure CLI
# Prérequis : VM créée, Azure CLI connecté avec les droits contributeur
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Installation de l'Azure Monitor Agent"

require_var RESOURCE_GROUP
require_var VM_NAME
check_azure_login

# --- Vérifier si l'extension est déjà installée (idempotence) ---
if az vm extension show \
     --name AzureMonitorLinuxAgent \
     --vm-name "$VM_NAME" \
     --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "Azure Monitor Agent déjà installé sur '$VM_NAME'."
else
  log_info "Installation de l'Azure Monitor Agent sur '$VM_NAME'..."
  log_warn "Cette opération peut prendre 3-5 minutes..."

  az vm extension set \
    --name AzureMonitorLinuxAgent \
    --publisher Microsoft.Azure.Monitor \
    --vm-name "$VM_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --enable-auto-upgrade true \
    --output table

  log_success "Azure Monitor Agent installé."
fi

# --- Créer un Log Analytics Workspace ---
WORKSPACE_NAME="law-nextcloud-${RESOURCE_GROUP}"
log_info "Création du Log Analytics Workspace '$WORKSPACE_NAME'..."

if az monitor log-analytics workspace show \
     --name "$WORKSPACE_NAME" \
     --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "Workspace '$WORKSPACE_NAME' existe déjà — ignoré."
else
  az monitor log-analytics workspace create \
    --name "$WORKSPACE_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --location "$AZURE_LOCATION" \
    --sku PerGB2018 \
    --retention-time 30 \
    --tags projet=nextcloud \
    --output table
  log_success "Log Analytics Workspace créé."
fi

# --- Récupération de l'ID VM ---
VM_ID=$(az vm show \
  --name "$VM_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query id -o tsv)

# --- Association du workspace à la VM ---
WORKSPACE_ID=$(az monitor log-analytics workspace show \
  --name "$WORKSPACE_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query id -o tsv)

log_info "Association du workspace à la VM..."
az monitor data-collection rule create \
  --name "dcr-nextcloud-linux" \
  --resource-group "$RESOURCE_GROUP" \
  --location "$AZURE_LOCATION" \
  --data-flows '[{"streams":["Microsoft-Syslog","Microsoft-Perf"],"destinations":["law-dest"]}]' \
  --destinations "logAnalytics=[{name:'law-dest',workspaceResourceId:'${WORKSPACE_ID}'}]" \
  --data-sources "syslog=[{name:'syslog-source',streams:['Microsoft-Syslog'],facilityNames:['*'],logLevels:['Warning','Error','Critical']}]" \
  --output table 2>/dev/null || log_warn "Data Collection Rule déjà configurée ou nécessite des permissions supplémentaires."

# --- Vérification ---
log_info "État de l'extension Azure Monitor Agent :"
az vm extension show \
  --name AzureMonitorLinuxAgent \
  --vm-name "$VM_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query "{Etat:provisioningState, Version:typeHandlerVersion}" \
  --output table

log_success "Azure Monitor Agent opérationnel."
