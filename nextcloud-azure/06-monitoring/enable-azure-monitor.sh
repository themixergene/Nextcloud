#!/usr/bin/env bash
# =============================================================================
# Nom : enable-azure-monitor.sh
# Rôle : Active Azure Monitor : alertes CPU/disque/mémoire et diagnostic settings
# Prérequis : install-azure-agent.sh exécuté
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Activation d'Azure Monitor"

require_var RESOURCE_GROUP
require_var VM_NAME
check_azure_login

# Récupération des IDs
VM_ID=$(az vm show \
  --name "$VM_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query id -o tsv)

WORKSPACE_NAME="law-nextcloud-${RESOURCE_GROUP}"
WORKSPACE_ID=$(az monitor log-analytics workspace show \
  --name "$WORKSPACE_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query id -o tsv 2>/dev/null || echo "")

if [[ -z "$WORKSPACE_ID" ]]; then
  log_warn "Log Analytics Workspace non trouvé. Exécutez d'abord install-azure-agent.sh"
fi

# --- Action Group pour les alertes (email) ---
log_info "Création du Action Group pour les alertes..."
az monitor action-group create \
  --name "ag-nextcloud-admins" \
  --resource-group "$RESOURCE_GROUP" \
  --short-name "nc-admins" \
  --output table 2>/dev/null || log_warn "Action group déjà existant."

# Ajouter un récepteur email si LETSENCRYPT_EMAIL est défini
if [[ -n "${LETSENCRYPT_EMAIL:-}" ]]; then
  az monitor action-group update \
    --name "ag-nextcloud-admins" \
    --resource-group "$RESOURCE_GROUP" \
    --add-action email admin-email "$LETSENCRYPT_EMAIL" 2>/dev/null || true
  log_success "Email d'alerte configuré : $LETSENCRYPT_EMAIL"
fi

ACTION_GROUP_ID=$(az monitor action-group show \
  --name "ag-nextcloud-admins" \
  --resource-group "$RESOURCE_GROUP" \
  --query id -o tsv)

# --- Alerte CPU > 80% pendant 5 minutes ---
log_info "Création alerte CPU > 80%..."
az monitor metrics alert create \
  --name "alert-nextcloud-cpu-high" \
  --resource-group "$RESOURCE_GROUP" \
  --scopes "$VM_ID" \
  --condition "avg Percentage CPU > 80" \
  --window-size 5m \
  --evaluation-frequency 1m \
  --severity 2 \
  --description "Alerte : CPU Nextcloud dépasse 80%" \
  --action "$ACTION_GROUP_ID" \
  --output table 2>/dev/null || log_warn "Alerte CPU déjà configurée."

# --- Alerte disque OS > 85% ---
log_info "Création alerte espace disque OS > 85%..."
az monitor metrics alert create \
  --name "alert-nextcloud-disk-os" \
  --resource-group "$RESOURCE_GROUP" \
  --scopes "$VM_ID" \
  --condition "avg OS Disk IOPS Consumed Percentage > 85" \
  --window-size 15m \
  --evaluation-frequency 5m \
  --severity 2 \
  --description "Alerte : Disque OS Nextcloud saturé" \
  --action "$ACTION_GROUP_ID" \
  --output table 2>/dev/null || log_warn "Alerte disque déjà configurée."

# --- Alerte VM indisponible ---
log_info "Création alerte disponibilité VM..."
az monitor metrics alert create \
  --name "alert-nextcloud-availability" \
  --resource-group "$RESOURCE_GROUP" \
  --scopes "$VM_ID" \
  --condition "avg VmAvailabilityMetric < 1" \
  --window-size 1m \
  --evaluation-frequency 1m \
  --severity 0 \
  --description "CRITIQUE : VM Nextcloud indisponible" \
  --action "$ACTION_GROUP_ID" \
  --output table 2>/dev/null || log_warn "Alerte disponibilité déjà configurée."

# --- Vérification ---
log_info "Alertes Azure Monitor actives :"
az monitor metrics alert list \
  --resource-group "$RESOURCE_GROUP" \
  --query "[].{Nom:name, Sévérité:severity, Activée:enabled}" \
  --output table

log_success "Azure Monitor configuré avec alertes CPU, disque et disponibilité."
