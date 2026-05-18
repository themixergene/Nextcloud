#!/usr/bin/env bash
# =============================================================================
# Nom : 03-install-lamp.sh
# Rôle : Installe Apache, MariaDB, PHP 8.2, Redis et tous les modules Nextcloud
# Prérequis : 01-update-system.sh exécuté
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Installation de la stack LAMP + Redis"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

# --- Ajout du dépôt PHP 8.2 (Ondrej Sury) ---
log_info "Ajout du dépôt PHP 8.2..."
if ! apt-cache show php8.2 &>/dev/null; then
  add-apt-repository ppa:ondrej/php -y
  apt-get update -qq
fi
log_success "Dépôt PHP disponible."

# --- Apache 2.4 ---
log_info "Installation d'Apache 2.4..."
apt-get install -y -qq apache2
systemctl enable apache2 --quiet
systemctl start apache2
log_success "Apache installé : $(apache2 -v | head -1)"

# --- MariaDB 10.6 ---
log_info "Installation de MariaDB 10.6..."
# Ajouter le dépôt MariaDB officiel pour la version 10.6
if ! apt-cache show mariadb-server-10.6 &>/dev/null; then
  curl -fsSL https://downloads.mariadb.com/MariaDB/mariadb_repo_setup | bash -s -- --mariadb-server-version="mariadb-10.6" --os-type=ubuntu --os-version=jammy
  apt-get update -qq
fi
apt-get install -y -qq mariadb-server mariadb-client
systemctl enable mariadb --quiet
systemctl start mariadb
log_success "MariaDB installé : $(mariadb --version)"

# --- Redis 7 ---
log_info "Installation de Redis 7..."
apt-get install -y -qq redis-server
systemctl enable redis-server --quiet
systemctl start redis-server
log_success "Redis installé : $(redis-server --version)"

# --- PHP 8.2 + modules Nextcloud ---
log_info "Installation de PHP 8.2 et des modules Nextcloud..."
PHP_MODULES=(
  php8.2
  libapache2-mod-php8.2
  php8.2-cli
  php8.2-common
  php8.2-fpm
  php8.2-gd
  php8.2-curl
  php8.2-mbstring
  php8.2-xml
  php8.2-zip
  php8.2-bz2
  php8.2-intl
  php8.2-gmp
  php8.2-bcmath
  php8.2-imagick
  php8.2-mysql
  php8.2-redis
  php8.2-apcu
  php8.2-ldap
  php8.2-smbclient
  php8.2-opcache
  php8.2-readline
  php8.2-pdo
)

apt-get install -y -qq "${PHP_MODULES[@]}"
log_success "PHP 8.2 installé : $(php8.2 --version | head -1)"

# --- Activation des modules Apache ---
log_info "Activation des modules Apache nécessaires..."
a2enmod rewrite headers env dir mime ssl setenvif
log_success "Modules Apache activés."

# --- Vérifications finales ---
log_info "État des services :"
for svc in apache2 mariadb redis-server; do
  if systemctl is-active "$svc" &>/dev/null; then
    log_success "  $svc : actif"
  else
    log_error "  $svc : INACTIF"
  fi
done

log_info "Modules PHP chargés :"
php8.2 -m | tr '\n' ' '
echo ""
log_success "Stack LAMP + Redis installée avec succès."
