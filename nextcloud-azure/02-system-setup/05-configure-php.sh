#!/usr/bin/env bash
# =============================================================================
# Nom : 05-configure-php.sh
# Rôle : Optimise PHP 8.2 pour Nextcloud (limites mémoire, OPcache, APCu)
# Prérequis : 03-install-lamp.sh exécuté
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration de PHP 8.2"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

PHP_INI_APACHE="/etc/php/8.2/apache2/php.ini"
PHP_INI_CLI="/etc/php/8.2/cli/php.ini"
PHP_CONF_DIR="/etc/php/8.2/apache2/conf.d"

# --- Fonction de modification sécurisée du php.ini ---
php_set() {
  local key="$1"
  local value="$2"
  local file="$3"
  if grep -q "^;*${key}" "$file"; then
    sed -i "s|^;*${key}.*|${key} = ${value}|" "$file"
  else
    echo "${key} = ${value}" >> "$file"
  fi
}

# --- Paramètres PHP pour Apache ---
log_info "Configuration de $PHP_INI_APACHE..."

# Mémoire et taille de fichiers
php_set "memory_limit"         "512M"        "$PHP_INI_APACHE"
php_set "upload_max_filesize"  "512M"        "$PHP_INI_APACHE"
php_set "post_max_size"        "512M"        "$PHP_INI_APACHE"
php_set "max_execution_time"   "300"         "$PHP_INI_APACHE"
php_set "max_input_time"       "300"         "$PHP_INI_APACHE"
php_set "default_charset"      "UTF-8"       "$PHP_INI_APACHE"
php_set "output_buffering"     "Off"         "$PHP_INI_APACHE"
log_success "Paramètres mémoire configurés."

# --- OPcache (recommandations officielles Nextcloud) ---
log_info "Configuration d'OPcache..."
cat > "${PHP_CONF_DIR}/99-nextcloud-opcache.ini" <<'EOF'
[opcache]
opcache.enable                = 1
opcache.enable_cli            = 1
opcache.interned_strings_buffer = 16
opcache.max_accelerated_files = 10000
opcache.memory_consumption    = 128
opcache.save_comments         = 1
opcache.revalidate_freq       = 1
EOF
log_success "OPcache configuré."

# --- APCu (cache utilisateur pour Nextcloud) ---
log_info "Configuration d'APCu..."
cat > "${PHP_CONF_DIR}/99-nextcloud-apcu.ini" <<'EOF'
[apcu]
apc.enable_cli     = 1
apc.shm_size       = 128M
apc.ttl            = 7200
apc.entries_hint   = 4096
EOF
log_success "APCu configuré."

# --- APCu pour CLI également (occ) ---
php_set "apc.enable_cli" "1" "$PHP_INI_CLI"

# --- Redémarrage Apache ---
log_info "Redémarrage d'Apache..."
systemctl restart apache2
log_success "Apache redémarré."

# --- Vérification ---
log_info "Configuration PHP active :"
php8.2 -i | grep -E "memory_limit|upload_max_filesize|opcache.enable|apc.enable" | head -10
log_success "PHP 8.2 configuré pour Nextcloud."
