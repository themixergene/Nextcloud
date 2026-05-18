#!/usr/bin/env bash
# =============================================================================
# Nom : 04-attach-data-disk.sh
# Rôle : Crée et attache un disque de données Premium SSD 128 Go à la VM
# Prérequis : 03-create-vm.sh exécuté
# Note : Le formatage/montage est fait dans 02-system-setup/02-mount-data-disk.sh
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Création et attachement du disque de données"

require_var RESOURCE_GROUP
require_var VM_NAME
require_var DATA_DISK_NAME
require_var DATA_DISK_SIZE_GB
require_var DATA_DISK_SKU
check_azure_login

# Vérifier si le disque existe déjà (idempotence)
if az disk show --name "$DATA_DISK_NAME" --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "Le disque '$DATA_DISK_NAME' existe déjà."

  # Vérifier s'il est déjà attaché à la VM
  ATTACHED_VM=$(az disk show \
    --name "$DATA_DISK_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --query "managedBy" -o tsv 2>/dev/null || true)

  if [[ -n "$ATTACHED_VM" ]]; then
    log_warn "Disque déjà attaché à : $ATTACHED_VM — aucune action."
  else
    log_info "Attachement du disque existant à la VM '$VM_NAME'..."
    az vm disk attach \
      --vm-name "$VM_NAME" \
      --resource-group "$RESOURCE_GROUP" \
      --name "$DATA_DISK_NAME" \
      --output table
    log_success "Disque attaché."
  fi
else
  # Créer le disque managé Premium SSD P10 (128 Go)
  log_info "Création du disque managé '$DATA_DISK_NAME' (${DATA_DISK_SIZE_GB} Go, ${DATA_DISK_SKU})..."
  az disk create \
    --name "$DATA_DISK_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --location "$AZURE_LOCATION" \
    --size-gb "$DATA_DISK_SIZE_GB" \
    --sku "$DATA_DISK_SKU" \
    --tags projet=nextcloud role=data \
    --output table
  log_success "Disque créé."

  # Attacher le disque à la VM
  log_info "Attachement du disque à la VM '$VM_NAME'..."
  az vm disk attach \
    --vm-name "$VM_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --name "$DATA_DISK_NAME" \
    --output table
  log_success "Disque attaché à la VM."
fi

# --- Vérification ---
log_info "Disques attachés à la VM '$VM_NAME' :"
az vm show \
  --name "$VM_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query "storageProfile.dataDisks[].{Nom:name, Taille:diskSizeGb, LUN:lun}" \
  --output table

log_success "Disque de données prêt. Formatage à effectuer dans 02-system-setup/02-mount-data-disk.sh"
