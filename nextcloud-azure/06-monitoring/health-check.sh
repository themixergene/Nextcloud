#!/usr/bin/env bash
# =============================================================================
# Nom : health-check.sh
# Rôle : Vérifie l'état de santé complet de l'installation Nextcloud
# Prérequis : Exécuter sur la VM en root
# Usage : sudo ./health-check.sh
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh" 2>/dev/null || {
  # Fallback si lancé hors du projet
  RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RESET='\033[0m'
  log_success() { echo -e "${GREEN}[✓]${RESET} $*"; }
  log_error()   { echo -e "${RED}[✗]${RESET} $*"; }
  log_warn()    { echo -e "${YELLOW}[⚠]${RESET} $*"; }
  log_info()    { echo -e "    $*"; }
}

load_env 2>/dev/null || true

echo ""
echo -e "\033[1;36m╔══════════════════════════════════════════════════╗\033[0m"
echo -e "\033[1;36m║     NEXTCLOUD HEALTH CHECK — $(date '+%Y-%m-%d %H:%M')    ║\033[0m"
echo -e "\033[1;36m╚══════════════════════════════════════════════════╝\033[0m"
echo ""

EXIT_CODE=0

# --- Fonction de vérification d'un service ---
check_service() {
  local service="$1"
  if systemctl is-active "$service" &>/dev/null; then
    log_success "Service $service : actif"
  else
    log_error "Service $service : INACTIF"
    EXIT_CODE=1
  fi
}

# --- 1. Services système ---
echo -e "\033[1m▶ Services système\033[0m"
check_service "apache2"
check_service "mariadb"
check_service "redis-server"
check_service "fail2ban"
echo ""

# --- 2. Espace disque ---
echo -e "\033[1m▶ Espace disque\033[0m"
NC_DATA="${DATA_MOUNT_POINT:-/var/nextcloud_data}"
DISK_USE=$(df -h "$NC_DATA" 2>/dev/null | awk 'NR==2{print $5}' | tr -d '%' || echo "100")
DISK_AVAIL=$(df -h "$NC_DATA" 2>/dev/null | awk 'NR==2{print $4}' || echo "?")

if [[ "$DISK_USE" -lt 80 ]]; then
  log_success "Disque $NC_DATA : ${DISK_USE}% utilisé (${DISK_AVAIL} libres)"
elif [[ "$DISK_USE" -lt 90 ]]; then
  log_warn "Disque $NC_DATA : ${DISK_USE}% utilisé — attention"
else
  log_error "Disque $NC_DATA : ${DISK_USE}% utilisé — CRITIQUE"
  EXIT_CODE=1
fi
echo ""

# --- 3. Taille de la base de données ---
echo -e "\033[1m▶ Base de données MariaDB\033[0m"
NC_DB="${NEXTCLOUD_DB_NAME:-nextcloud}"
NC_DB_SIZE=$(mariadb -u root -e \
  "SELECT ROUND(SUM(data_length + index_length) / 1024 / 1024, 2) AS 'MB'
   FROM information_schema.tables WHERE table_schema='${NC_DB}';" \
  -s -N 2>/dev/null || echo "N/A")
log_info "Taille de la DB '$NC_DB' : ${NC_DB_SIZE} MB"

# Vérifier la connexion
if mariadb -u "${NEXTCLOUD_DB_USER:-nextcloud}" -p"${NEXTCLOUD_DB_PASS:-}" \
     "${NC_DB}" -e "SELECT 1" &>/dev/null 2>&1; then
  log_success "Connexion MariaDB : OK"
else
  log_error "Connexion MariaDB : ÉCHEC"
  EXIT_CODE=1
fi
echo ""

# --- 4. Redis ---
echo -e "\033[1m▶ Redis\033[0m"
REDIS_SOCK="/var/run/redis/redis-server.sock"
if [[ -S "$REDIS_SOCK" ]]; then
  REDIS_PONG=$(redis-cli -s "$REDIS_SOCK" ping 2>/dev/null || echo "FAIL")
  if [[ "$REDIS_PONG" == "PONG" ]]; then
    log_success "Redis socket : OK"
    REDIS_USED=$(redis-cli -s "$REDIS_SOCK" info memory 2>/dev/null | grep used_memory_human | cut -d: -f2 | tr -d ' \r' || echo "?")
    log_info "Mémoire Redis utilisée : $REDIS_USED"
  else
    log_error "Redis socket : ne répond pas"
    EXIT_CODE=1
  fi
else
  log_error "Socket Redis absent : $REDIS_SOCK"
  EXIT_CODE=1
fi
echo ""

# --- 5. Nextcloud (occ status) ---
echo -e "\033[1m▶ Nextcloud application\033[0m"
NC_PATH="/var/www/nextcloud"
if [[ -f "${NC_PATH}/occ" ]]; then
  NC_STATUS=$(sudo -u www-data php "${NC_PATH}/occ" status 2>/dev/null || echo "ERREUR")
  if echo "$NC_STATUS" | grep -q "installed: true"; then
    log_success "Nextcloud : installé"
  else
    log_error "Nextcloud : non installé ou erreur"
    EXIT_CODE=1
  fi
  if echo "$NC_STATUS" | grep -q "maintenance: false"; then
    log_success "Mode maintenance : désactivé"
  else
    log_warn "Mode maintenance : ACTIF"
  fi
  NC_VERSION=$(echo "$NC_STATUS" | grep "version:" | awk '{print $NF}' || echo "?")
  log_info "Version : $NC_VERSION"
else
  log_error "Nextcloud non trouvé dans $NC_PATH"
  EXIT_CODE=1
fi
echo ""

# --- 6. HTTPS ---
echo -e "\033[1m▶ Accès HTTPS\033[0m"
NC_DOMAIN="${NEXTCLOUD_DOMAIN:-}"
if [[ -n "$NC_DOMAIN" ]]; then
  HTTP_CODE=$(curl -sI -o /dev/null -w "%{http_code}" --max-time 10 "https://${NC_DOMAIN}" 2>/dev/null || echo "000")
  if [[ "$HTTP_CODE" =~ ^(200|302|301)$ ]]; then
    log_success "HTTPS https://${NC_DOMAIN} : HTTP $HTTP_CODE"
  else
    log_error "HTTPS https://${NC_DOMAIN} : HTTP $HTTP_CODE"
    EXIT_CODE=1
  fi
  # Vérification du certificat TLS
  CERT_EXPIRE=$(echo | openssl s_client -servername "$NC_DOMAIN" -connect "${NC_DOMAIN}:443" 2>/dev/null | \
    openssl x509 -noout -dates 2>/dev/null | grep notAfter | cut -d= -f2 || echo "?")
  log_info "Expiration du certificat TLS : $CERT_EXPIRE"
else
  log_warn "NEXTCLOUD_DOMAIN non défini — vérification HTTPS ignorée"
fi
echo ""

# --- 7. Cron ---
echo -e "\033[1m▶ Tâches planifiées\033[0m"
if [[ -f "/etc/cron.d/nextcloud" ]]; then
  log_success "Cron Nextcloud : configuré"
else
  log_warn "Cron Nextcloud : fichier /etc/cron.d/nextcloud absent"
fi
echo ""

# --- Résumé ---
echo -e "\033[1m══════════════════════════════════════════════════\033[0m"
if [[ $EXIT_CODE -eq 0 ]]; then
  log_success "BILAN : Système SAIN — tout est opérationnel."
else
  log_error "BILAN : Des problèmes ont été détectés. Vérifiez les erreurs ci-dessus."
fi
echo ""
exit $EXIT_CODE
