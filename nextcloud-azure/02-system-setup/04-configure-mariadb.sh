#!/usr/bin/env bash
# =============================================================================
# Nom : 04-configure-mariadb.sh
# Rôle : Sécurise MariaDB et crée la base de données Nextcloud
# Prérequis : 03-install-lamp.sh exécuté
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration de MariaDB"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

require_var NEXTCLOUD_DB_NAME
require_var NEXTCLOUD_DB_USER
require_var NEXTCLOUD_DB_PASS

# --- Sécurisation non-interactive (équivalent mysql_secure_installation) ---
log_info "Sécurisation de MariaDB..."
mariadb -u root <<SQL
  -- Supprimer les utilisateurs anonymes
  DELETE FROM mysql.user WHERE User='';
  -- Supprimer la base test
  DROP DATABASE IF EXISTS test;
  DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
  -- Désactiver le login root à distance
  DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
  -- Appliquer les changements
  FLUSH PRIVILEGES;
SQL
log_success "MariaDB sécurisé."

# --- Optimisations InnoDB pour Nextcloud ---
log_info "Application des paramètres InnoDB recommandés..."
cat > /etc/mysql/mariadb.conf.d/99-nextcloud.cnf <<'EOF'
[mysqld]
# Optimisations recommandées par Nextcloud
innodb_file_per_table       = 1
innodb_buffer_pool_size     = 256M
innodb_log_file_size        = 64M
innodb_flush_log_at_trx_commit = 2
transaction_isolation       = READ-COMMITTED
binlog_format               = ROW

# Encodage
character_set_server        = utf8mb4
collation_server            = utf8mb4_general_ci

# Performance
query_cache_type            = 0
query_cache_size            = 0
join_buffer_size            = 128K
sort_buffer_size            = 2M
EOF
log_success "Paramètres InnoDB appliqués."

# Redémarrer MariaDB pour appliquer la config
systemctl restart mariadb
log_info "MariaDB redémarré."

# --- Création de la base et de l'utilisateur Nextcloud ---
log_info "Création de la base '$NEXTCLOUD_DB_NAME' et de l'utilisateur '$NEXTCLOUD_DB_USER'..."
mariadb -u root <<SQL
  CREATE DATABASE IF NOT EXISTS \`${NEXTCLOUD_DB_NAME}\`
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_general_ci;

  CREATE USER IF NOT EXISTS '${NEXTCLOUD_DB_USER}'@'localhost'
    IDENTIFIED BY '${NEXTCLOUD_DB_PASS}';

  GRANT ALL PRIVILEGES ON \`${NEXTCLOUD_DB_NAME}\`.*
    TO '${NEXTCLOUD_DB_USER}'@'localhost';

  FLUSH PRIVILEGES;
SQL
log_success "Base de données et utilisateur créés."

# --- Vérification ---
log_info "Vérification de l'accès à la base :"
mariadb -u "$NEXTCLOUD_DB_USER" -p"$NEXTCLOUD_DB_PASS" "$NEXTCLOUD_DB_NAME" \
  -e "SELECT 'Connexion OK' AS statut;" 2>/dev/null
log_success "MariaDB configuré pour Nextcloud."
