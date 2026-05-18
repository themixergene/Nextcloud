#!/usr/bin/env bash
# =============================================================================
# Nom : 02-create-network.sh
# Rôle : Crée le VNet, le subnet, l'IP publique statique et le NSG Azure
# Prérequis : 01-create-resource-group.sh exécuté
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration réseau Azure"

require_var RESOURCE_GROUP
require_var VNET_NAME
require_var VNET_PREFIX
require_var SUBNET_NAME
require_var SUBNET_PREFIX
require_var PUBLIC_IP_NAME
require_var DNS_LABEL
require_var NSG_NAME
check_azure_login

# --- Création du VNet ---
log_info "Création du VNet '$VNET_NAME' ($VNET_PREFIX)..."
if az network vnet show --name "$VNET_NAME" --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "VNet '$VNET_NAME' existe déjà — ignoré."
else
  az network vnet create \
    --name "$VNET_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --location "$AZURE_LOCATION" \
    --address-prefix "$VNET_PREFIX" \
    --tags projet=nextcloud \
    --output table
  log_success "VNet '$VNET_NAME' créé."
fi

# --- Création du Subnet ---
log_info "Création du subnet '$SUBNET_NAME' ($SUBNET_PREFIX)..."
if az network vnet subnet show \
     --name "$SUBNET_NAME" \
     --vnet-name "$VNET_NAME" \
     --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "Subnet '$SUBNET_NAME' existe déjà — ignoré."
else
  az network vnet subnet create \
    --name "$SUBNET_NAME" \
    --vnet-name "$VNET_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --address-prefix "$SUBNET_PREFIX" \
    --output table
  log_success "Subnet '$SUBNET_NAME' créé."
fi

# --- Création de l'IP publique statique ---
log_info "Création de l'IP publique statique '$PUBLIC_IP_NAME'..."
if az network public-ip show --name "$PUBLIC_IP_NAME" --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "IP publique '$PUBLIC_IP_NAME' existe déjà — ignorée."
else
  az network public-ip create \
    --name "$PUBLIC_IP_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --location "$AZURE_LOCATION" \
    --allocation-method Static \
    --sku Standard \
    --dns-name "$DNS_LABEL" \
    --tags projet=nextcloud \
    --output table
  log_success "IP publique statique créée avec le label DNS '$DNS_LABEL'."
fi

# --- Création du NSG ---
log_info "Création du NSG '$NSG_NAME'..."
if az network nsg show --name "$NSG_NAME" --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "NSG '$NSG_NAME' existe déjà — ignoré."
else
  az network nsg create \
    --name "$NSG_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --location "$AZURE_LOCATION" \
    --tags projet=nextcloud \
    --output table
  log_success "NSG '$NSG_NAME' créé."
fi

# --- Vérification ---
log_info "FQDN alloué :"
az network public-ip show \
  --name "$PUBLIC_IP_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query "dnsSettings.fqdn" -o tsv
log_success "Réseau configuré avec succès."
