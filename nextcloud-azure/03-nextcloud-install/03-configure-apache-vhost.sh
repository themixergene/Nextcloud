#!/usr/bin/env bash
# =============================================================================
# Nom : 03-configure-apache-vhost.sh
# Rôle : Génère et active le VirtualHost Apache pour Nextcloud
# Prérequis : 03-install-lamp.sh, Nextcloud installé dans /var/www/nextcloud
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration du VirtualHost Apache"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

require_var NEXTCLOUD_DOMAIN

TEMPLATE_FILE="$(dirname "$0")/apache-vhost.conf.template"
VHOST_FILE="/etc/apache2/sites-available/nextcloud.conf"

if [[ ! -f "$TEMPLATE_FILE" ]]; then
  log_error "Template introuvable : $TEMPLATE_FILE"
  exit 1
fi

# --- Génération du fichier de configuration à partir du template ---
log_info "Génération du VirtualHost pour '$NEXTCLOUD_DOMAIN'..."
sed "s|{{NEXTCLOUD_DOMAIN}}|${NEXTCLOUD_DOMAIN}|g" "$TEMPLATE_FILE" > "$VHOST_FILE"
log_success "Fichier généré : $VHOST_FILE"

# --- Activation des modules Apache nécessaires ---
log_info "Activation des modules Apache..."
a2enmod rewrite headers env dir mime ssl setenvif deflate
log_success "Modules activés."

# --- Désactivation du site par défaut ---
if a2query -s 000-default &>/dev/null; then
  a2dissite 000-default
  log_info "Site par défaut désactivé."
fi
if a2query -s default-ssl &>/dev/null; then
  a2dissite default-ssl
  log_info "Site SSL par défaut désactivé."
fi

# --- Activation du site Nextcloud ---
log_info "Activation du site Nextcloud..."
a2ensite nextcloud
log_success "Site Nextcloud activé."

# --- Test de la configuration Apache ---
log_info "Test de la configuration Apache..."
apache2ctl configtest
log_success "Configuration Apache valide."

# --- Rechargement Apache ---
log_info "Rechargement d'Apache..."
systemctl reload apache2
log_success "Apache rechargé."

# --- Vérification ---
log_info "Sites Apache actifs :"
a2query -s
log_success "VirtualHost Apache configuré pour Nextcloud."
log_warn "Le HTTPS ne fonctionnera qu'après 04-enable-https-letsencrypt.sh"
