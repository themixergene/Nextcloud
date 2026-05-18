#!/usr/bin/env bash
# =============================================================================
# Nom : 01-configure-ufw.sh
# Rôle : Configure le pare-feu UFW sur la VM (couche complémentaire au NSG)
# Prérequis : Exécuter sur la VM Ubuntu 22.04 en root
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration du pare-feu UFW"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

# --- Installation de UFW ---
apt-get install -y -qq ufw
log_info "UFW installé."

# --- Règles par défaut ---
log_info "Application des règles par défaut..."
ufw --force reset
ufw default deny incoming
ufw default allow outgoing
log_success "Règles par défaut : entrée refusée, sortie autorisée."

# --- Règles d'entrée autorisées ---
log_info "Ouverture du port SSH (22)..."
ufw allow 22/tcp comment "SSH"

log_info "Ouverture du port HTTP (80)..."
ufw allow 80/tcp comment "HTTP → redirection HTTPS"

log_info "Ouverture du port HTTPS (443)..."
ufw allow 443/tcp comment "HTTPS Nextcloud"

# --- Activation de UFW ---
log_info "Activation de UFW..."
ufw --force enable
log_success "UFW activé."

# --- Limitation du rate SSH (brute-force) ---
ufw limit ssh comment "Limite tentatives SSH"
log_success "Limitation de débit SSH activée."

# --- Vérification ---
log_info "Règles UFW actives :"
ufw status verbose

log_success "Pare-feu UFW configuré et opérationnel."
