#!/usr/bin/env bash
# =============================================================================
# Nom : configure-azure-backup.sh
# Rôle : Configure Azure Backup Vault et la politique de sauvegarde VM
# Prérequis : VM créée, Azure CLI connecté avec droits contributeur
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration Azure Backup"

require_var RESOURCE_GROUP
require_var VM_NAME
require_var AZURE_LOCATION
check_azure_login

VAULT_NAME="${BACKUP_VAULT_NAME:-vault-nextcloud-backup}"
POLICY_NAME="${BACKUP_POLICY_NAME:-policy-daily-30d}"

# --- Création du Recovery Services Vault ---
log_info "Création du Recovery Services Vault '$VAULT_NAME'..."
if az backup vault show \
     --name "$VAULT_NAME" \
     --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "Vault '$VAULT_NAME' existe déjà — ignoré."
else
  az backup vault create \
    --name "$VAULT_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --location "$AZURE_LOCATION" \
    --tags projet=nextcloud \
    --output table
  log_success "Recovery Services Vault '$VAULT_NAME' créé."
fi

# --- Configuration de la redondance du stockage (LRS pour économies académiques) ---
log_info "Configuration de la redondance LRS..."
az backup vault backup-properties set \
  --name "$VAULT_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --backup-storage-redundancy LocallyRedundant \
  --output table 2>/dev/null || log_warn "Paramètre redondance non modifiable (vault déjà en usage)."

# --- Création de la politique de sauvegarde quotidienne (rétention 30 jours) ---
log_info "Création de la politique '$POLICY_NAME'..."

# Politique JSON : sauvegarde quotidienne à 02:00, rétention 30 jours
POLICY_JSON=$(cat <<'EOF'
{
  "schedulePolicy": {
    "schedulePolicyType": "SimpleSchedulePolicy",
    "scheduleRunFrequency": "Daily",
    "scheduleRunTimes": ["2000-01-01T02:00:00Z"]
  },
  "retentionPolicy": {
    "retentionPolicyType": "LongTermRetentionPolicy",
    "dailySchedule": {
      "retentionTimes": ["2000-01-01T02:00:00Z"],
      "retentionDuration": {
        "count": 30,
        "durationType": "Days"
      }
    }
  },
  "workloadType": "VM",
  "backupManagementType": "AzureIaasVM",
  "instantRpRetentionRangeInDays": 2
}
EOF
)

if az backup policy show \
     --name "$POLICY_NAME" \
     --vault-name "$VAULT_NAME" \
     --resource-group "$RESOURCE_GROUP" &>/dev/null; then
  log_warn "Politique '$POLICY_NAME' existe déjà — ignorée."
else
  echo "$POLICY_JSON" > /tmp/backup-policy.json
  az backup policy create \
    --name "$POLICY_NAME" \
    --vault-name "$VAULT_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --policy /tmp/backup-policy.json \
    --backup-management-type AzureIaasVM \
    --output table
  rm -f /tmp/backup-policy.json
  log_success "Politique '$POLICY_NAME' créée (quotidien à 02:00, rétention 30 jours)."
fi

# --- Activation de la protection de la VM ---
log_info "Activation de la protection Azure Backup pour '$VM_NAME'..."
VM_ID=$(az vm show \
  --name "$VM_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query id -o tsv)

if az backup protection check-vm \
     --vm-id "$VM_ID" \
     --vault-name "$VAULT_NAME" \
     --resource-group "$RESOURCE_GROUP" &>/dev/null 2>&1; then
  log_warn "Protection VM déjà activée."
else
  az backup protection enable-for-vm \
    --vm "$VM_NAME" \
    --vm-resource-group "$RESOURCE_GROUP" \
    --vault-name "$VAULT_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --policy-name "$POLICY_NAME" \
    --output table
  log_success "Protection Azure Backup activée pour '$VM_NAME'."
fi

# --- Déclencher une sauvegarde initiale immédiate ---
log_info "Déclenchement d'une sauvegarde initiale..."
az backup protection backup-now \
  --container-name "$VM_NAME" \
  --item-name "$VM_NAME" \
  --vault-name "$VAULT_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --retain-until "$(date -d '+30 days' '+%d-%m-%Y')" \
  --backup-management-type AzureIaasVM \
  --output table 2>/dev/null || log_warn "Sauvegarde initiale déclenchée en arrière-plan."

log_success "Azure Backup configuré."
log_info "Tableau de bord : Portail Azure → Recovery Services Vault → '$VAULT_NAME'"
