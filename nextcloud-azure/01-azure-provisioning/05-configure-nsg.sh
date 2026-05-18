#!/usr/bin/env bash
# =============================================================================
# Nom : 05-configure-nsg.sh
# Rôle : Configure les règles de sécurité réseau (NSG) pour la VM Nextcloud
# Prérequis : 02-create-network.sh exécuté
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration des règles NSG"

require_var RESOURCE_GROUP
require_var NSG_NAME
require_var SSH_SOURCE_IP
check_azure_login

# Fonction pour créer une règle NSG si elle n'existe pas
create_nsg_rule() {
  local rule_name="$1"
  local priority="$2"
  local port="$3"
  local protocol="$4"
  local source="$5"
  local description="$6"

  if az network nsg rule show \
       --name "$rule_name" \
       --nsg-name "$NSG_NAME" \
       --resource-group "$RESOURCE_GROUP" &>/dev/null; then
    log_warn "Règle '$rule_name' existe déjà — ignorée."
  else
    log_info "Création règle '$rule_name' (port $port, priorité $priority)..."
    az network nsg rule create \
      --name "$rule_name" \
      --nsg-name "$NSG_NAME" \
      --resource-group "$RESOURCE_GROUP" \
      --priority "$priority" \
      --protocol "$protocol" \
      --destination-port-range "$port" \
      --source-address-prefix "$source" \
      --destination-address-prefix "*" \
      --access Allow \
      --direction Inbound \
      --description "$description" \
      --output table
    log_success "Règle '$rule_name' créée."
  fi
}

# --- Règle SSH (port 22) — source restreinte ---
# SSH_SOURCE_IP doit être votre IP fixe en production (ex : 203.0.113.0/32)
create_nsg_rule \
  "AllowSSH" \
  "1000" \
  "22" \
  "Tcp" \
  "$SSH_SOURCE_IP" \
  "Accès SSH restreint"

# --- Règle HTTP (port 80) — pour redirection vers HTTPS et Certbot ---
create_nsg_rule \
  "AllowHTTP" \
  "1010" \
  "80" \
  "Tcp" \
  "*" \
  "HTTP public pour redirection HTTPS et renouvellement Certbot"

# --- Règle HTTPS (port 443) ---
create_nsg_rule \
  "AllowHTTPS" \
  "1020" \
  "443" \
  "Tcp" \
  "*" \
  "HTTPS Nextcloud"

# --- Vérification ---
log_info "Règles NSG actives sur '$NSG_NAME' :"
az network nsg rule list \
  --nsg-name "$NSG_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query "[].{Nom:name, Priorité:priority, Port:destinationPortRange, Acces:access, Source:sourceAddressPrefix}" \
  --output table

log_success "NSG configuré. Tout le trafic entrant non listé est refusé par défaut."
