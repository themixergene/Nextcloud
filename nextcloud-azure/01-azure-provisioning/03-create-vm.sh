#!/usr/bin/env bash
# =============================================================================
# Nom : 03-create-vm.sh
# Rôle : Crée la machine virtuelle Azure pour Nextcloud
# Prérequis : 01-create-resource-group.sh, 02-create-network.sh exécutés
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Création de la VM Azure"

require_var RESOURCE_GROUP
require_var VM_NAME
require_var VM_SIZE
require_var VM_IMAGE
require_var ADMIN_USERNAME
require_var SSH_PUBLIC_KEY_PATH
require_var VNET_NAME
require_var SUBNET_NAME
require_var PUBLIC_IP_NAME
require_var NSG_NAME
check_azure_login

# Vérifier que la clé SSH publique existe
if [[ ! -f "${SSH_PUBLIC_KEY_PATH/#\~/$HOME}" ]]; then
  log_error "Clé SSH publique introuvable : $SSH_PUBLIC_KEY_PATH"
  log_error "Générez-la avec : ssh-keygen -t rsa -b 4096"
  exit 1
fi

# Vérifier si la VM existe déjà (idempotence)
if az vm show --name "$VM_NAME" --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "La VM '$VM_NAME' existe déjà — aucune action."
else
  log_info "Création de la VM '$VM_NAME' (taille : $VM_SIZE)..."
  log_warn "Cette opération peut prendre 3-5 minutes..."

  az vm create \
    --name "$VM_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --location "$AZURE_LOCATION" \
    --image "$VM_IMAGE" \
    --size "$VM_SIZE" \
    --admin-username "$ADMIN_USERNAME" \
    --ssh-key-values "$SSH_PUBLIC_KEY_PATH" \
    --vnet-name "$VNET_NAME" \
    --subnet "$SUBNET_NAME" \
    --public-ip-address "$PUBLIC_IP_NAME" \
    --nsg "$NSG_NAME" \
    --os-disk-size-gb 30 \
    --os-disk-sku Premium_LRS \
    --storage-sku os=Premium_LRS \
    --tags projet=nextcloud role=web-server \
    --output table

  log_success "VM '$VM_NAME' créée."
fi

# --- Récupération de l'IP publique ---
PUBLIC_IP=$(az network public-ip show \
  --name "$PUBLIC_IP_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query ipAddress -o tsv)

log_success "VM démarrée."
log_info "IP publique : $PUBLIC_IP"
log_info "Connexion SSH : ssh ${ADMIN_USERNAME}@${PUBLIC_IP}"

# --- Vérification ---
az vm show --name "$VM_NAME" --resource-group "$RESOURCE_GROUP" \
  --query "{Nom:name, Taille:hardwareProfile.vmSize, Etat:provisioningState}" \
  --output table
