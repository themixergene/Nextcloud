#!/usr/bin/env bash
# =============================================================================
# Nom : 01-update-system.sh
# Rôle : Met à jour le système, configure timezone, locale et mises à jour auto
# Prérequis : Exécuter sur la VM Ubuntu 22.04 en tant que root ou sudo
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Mise à jour et configuration système"

# Vérifier les droits root
if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

# --- Mise à jour du système ---
log_info "Mise à jour des paquets système..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get full-upgrade -y -qq \
  -o Dpkg::Options::="--force-confdef" \
  -o Dpkg::Options::="--force-confold"
log_success "Système mis à jour."

# --- Paquets essentiels ---
log_info "Installation des paquets essentiels..."
apt-get install -y -qq \
  curl wget gnupg2 software-properties-common \
  apt-transport-https ca-certificates \
  unzip bzip2 tar \
  net-tools htop vim \
  unattended-upgrades apt-listchanges
log_success "Paquets essentiels installés."

# --- Mises à jour automatiques de sécurité ---
log_info "Configuration des mises à jour automatiques de sécurité..."
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
EOF
systemctl enable unattended-upgrades --quiet
systemctl start unattended-upgrades
log_success "Mises à jour automatiques activées."

# --- Fuseau horaire ---
log_info "Configuration du fuseau horaire Europe/Paris..."
timedatectl set-timezone Europe/Paris
log_success "Timezone : $(timedatectl show --property=Timezone --value)"

# --- Locale française ---
log_info "Configuration de la locale fr_FR.UTF-8..."
locale-gen fr_FR.UTF-8
update-locale LANG=fr_FR.UTF-8 LC_ALL=fr_FR.UTF-8
log_success "Locale configurée."

# --- Nom d'hôte ---
log_info "Configuration du hostname..."
hostnamectl set-hostname "$VM_NAME" 2>/dev/null || true
log_info "Hostname : $(hostname)"

log_success "Configuration système terminée."
