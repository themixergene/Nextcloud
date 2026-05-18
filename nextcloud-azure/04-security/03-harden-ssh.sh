#!/usr/bin/env bash
# =============================================================================
# Nom : 03-harden-ssh.sh
# Rôle : Durcissement de la configuration SSH pour la VM Nextcloud
# Prérequis : Votre clé SSH publique doit être dans authorized_keys AVANT
#             d'exécuter ce script (PasswordAuthentication sera désactivé)
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Durcissement SSH"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

SSHD_CONFIG="/etc/ssh/sshd_config"

# Sauvegarde préventive
cp -f "$SSHD_CONFIG" "${SSHD_CONFIG}.bak.$(date +%Y%m%d)"
log_info "Sauvegarde : ${SSHD_CONFIG}.bak.$(date +%Y%m%d)"

# Vérifier qu'une clé SSH est bien en place avant de désactiver les mots de passe
AUTHORIZED_KEYS="/home/${ADMIN_USERNAME:-azureuser}/.ssh/authorized_keys"
if [[ ! -s "$AUTHORIZED_KEYS" ]]; then
  log_error "Aucune clé SSH trouvée dans $AUTHORIZED_KEYS"
  log_error "DANGER : désactiver PasswordAuthentication vous lockera hors du serveur!"
  exit 1
fi
log_success "Clé SSH détectée dans $AUTHORIZED_KEYS"

# --- Fonction de modification sécurisée de sshd_config ---
sshd_set() {
  local key="$1"
  local value="$2"
  if grep -qE "^#?${key}" "$SSHD_CONFIG"; then
    sed -i "s|^#*${key}.*|${key} ${value}|" "$SSHD_CONFIG"
  else
    echo "${key} ${value}" >> "$SSHD_CONFIG"
  fi
}

# --- Application des paramètres de durcissement ---
log_info "Application des paramètres SSH sécurisés..."

sshd_set "PermitRootLogin"          "no"
sshd_set "PasswordAuthentication"   "no"
sshd_set "PubkeyAuthentication"     "yes"
sshd_set "MaxAuthTries"             "3"
sshd_set "MaxSessions"              "5"
sshd_set "X11Forwarding"            "no"
sshd_set "AllowAgentForwarding"     "no"
sshd_set "AllowTcpForwarding"       "no"
sshd_set "PermitEmptyPasswords"     "no"
sshd_set "ChallengeResponseAuthentication" "no"
sshd_set "UsePAM"                   "yes"
sshd_set "ClientAliveInterval"      "300"
sshd_set "ClientAliveCountMax"      "2"
sshd_set "LoginGraceTime"           "30"
sshd_set "LogLevel"                 "VERBOSE"

# Restreindre les utilisateurs autorisés
sshd_set "AllowUsers" "${ADMIN_USERNAME:-azureuser}"

log_success "Paramètres SSH appliqués."

# --- Validation de la configuration ---
log_info "Validation de la configuration sshd..."
sshd -t
log_success "Configuration sshd valide."

# --- Redémarrage du service SSH ---
log_info "Redémarrage de sshd..."
systemctl restart sshd
log_success "sshd redémarré avec les nouveaux paramètres."

# --- Vérification ---
log_info "Configuration SSH active :"
sshd -T 2>/dev/null | grep -E "permitrootlogin|passwordauthentication|maxauthtries|pubkeyauthentication"

log_success "SSH durci. Connexion uniquement par clé SSH pour l'utilisateur '${ADMIN_USERNAME:-azureuser}'."
