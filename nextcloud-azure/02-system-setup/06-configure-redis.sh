#!/usr/bin/env bash
# =============================================================================
# Nom : 06-configure-redis.sh
# Rôle : Configure Redis en socket Unix pour Nextcloud (cache + verrouillage)
# Prérequis : 03-install-lamp.sh exécuté
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration de Redis"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

REDIS_CONF="/etc/redis/redis.conf"
REDIS_SOCKET="/var/run/redis/redis-server.sock"

# --- Sauvegarde de la config existante ---
cp -f "$REDIS_CONF" "${REDIS_CONF}.bak.$(date +%Y%m%d)" 2>/dev/null || true

# --- Configuration Redis en socket Unix ---
log_info "Configuration Redis avec socket Unix..."

# Désactiver l'écoute TCP (sécurité : Redis n'écoute que sur socket local)
sed -i 's/^port [0-9]*/port 0/' "$REDIS_CONF"
# Désactiver le binding TCP
sed -i 's/^bind 127.0.0.1/#bind 127.0.0.1/' "$REDIS_CONF"

# Activer le socket Unix
if grep -q "^unixsocket " "$REDIS_CONF"; then
  sed -i "s|^unixsocket .*|unixsocket ${REDIS_SOCKET}|" "$REDIS_CONF"
else
  cat >> "$REDIS_CONF" <<EOF

# Configuration socket Unix pour Nextcloud
unixsocket ${REDIS_SOCKET}
unixsocketperm 770
EOF
fi

# --- Mémoire maximale ---
if grep -q "^maxmemory " "$REDIS_CONF"; then
  sed -i 's/^maxmemory .*/maxmemory 256mb/' "$REDIS_CONF"
else
  echo "maxmemory 256mb" >> "$REDIS_CONF"
  echo "maxmemory-policy allkeys-lru" >> "$REDIS_CONF"
fi

log_success "Redis configuré en socket Unix."

# --- Permissions du socket ---
log_info "Configuration des permissions du socket Redis..."
# Créer le dossier socket si nécessaire
mkdir -p "$(dirname "$REDIS_SOCKET")"
chown redis:redis "$(dirname "$REDIS_SOCKET")"

# Ajouter www-data au groupe redis
usermod -a -G redis www-data
log_success "Utilisateur www-data ajouté au groupe redis."

# --- Redémarrage Redis ---
log_info "Redémarrage de Redis..."
systemctl restart redis-server
systemctl enable redis-server --quiet

# Attendre que le socket soit créé
sleep 1

# --- Vérification ---
if [[ -S "$REDIS_SOCKET" ]]; then
  log_success "Socket Redis disponible : $REDIS_SOCKET"
  redis-cli -s "$REDIS_SOCKET" ping
else
  log_error "Socket Redis non créé : $REDIS_SOCKET"
  systemctl status redis-server --no-pager
  exit 1
fi

log_success "Redis configuré et opérationnel."
