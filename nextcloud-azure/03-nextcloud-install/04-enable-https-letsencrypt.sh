#!/usr/bin/env bash
# =============================================================================
# Nom : 04-enable-https-letsencrypt.sh
# Rôle : Installe Certbot et obtient un certificat TLS Let's Encrypt pour Nextcloud
# Prérequis : DNS propagé, ports 80 et 443 ouverts, Apache configuré
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"
load_env

log_section "Configuration HTTPS avec Let's Encrypt"

if [[ $EUID -ne 0 ]]; then
  log_error "Ce script doit être exécuté en root (sudo)."
  exit 1
fi

require_var NEXTCLOUD_DOMAIN
require_var LETSENCRYPT_EMAIL

# --- Installation de Certbot via snap ---
log_info "Installation de Certbot via snap..."
if ! command -v certbot &>/dev/null; then
  snap install --classic certbot
  ln -sf /snap/bin/certbot /usr/bin/certbot
  log_success "Certbot installé via snap."
else
  snap refresh certbot 2>/dev/null || true
  log_warn "Certbot déjà installé — mis à jour."
fi

# --- Vérification DNS avant de demander le certificat ---
log_info "Vérification DNS pour '$NEXTCLOUD_DOMAIN'..."
RESOLVED_IP=$(dig +short "$NEXTCLOUD_DOMAIN" 2>/dev/null | tail -1 || true)
if [[ -z "$RESOLVED_IP" ]]; then
  log_warn "Le domaine '$NEXTCLOUD_DOMAIN' ne résout pas encore."
  log_warn "Assurez-vous que le DNS est propagé avant de continuer."
fi

# --- Obtention du certificat Let's Encrypt ---
# Vérifier si un certificat existe déjà (idempotence)
if [[ -d "/etc/letsencrypt/live/${NEXTCLOUD_DOMAIN}" ]]; then
  log_warn "Certificat déjà présent pour '$NEXTCLOUD_DOMAIN'."
  log_info "Pour le renouveler : certbot renew"
else
  log_info "Demande du certificat TLS pour '$NEXTCLOUD_DOMAIN'..."
  log_warn "Certbot va temporairement arrêter Apache pour la validation — quelques secondes."

  certbot --apache \
    -d "$NEXTCLOUD_DOMAIN" \
    --non-interactive \
    --agree-tos \
    --email "$LETSENCRYPT_EMAIL" \
    --redirect \
    --hsts \
    --staple-ocsp \
    --rsa-key-size 4096

  log_success "Certificat TLS obtenu pour '$NEXTCLOUD_DOMAIN'."
fi

# --- Hook de renouvellement automatique ---
log_info "Configuration du hook de renouvellement..."
cat > /etc/letsencrypt/renewal-hooks/deploy/reload-apache.sh <<'EOF'
#!/usr/bin/env bash
systemctl reload apache2
EOF
chmod +x /etc/letsencrypt/renewal-hooks/deploy/reload-apache.sh
log_success "Hook de rechargement Apache configuré."

# --- Test de renouvellement automatique ---
log_info "Test du renouvellement automatique..."
certbot renew --dry-run --quiet
log_success "Renouvellement automatique opérationnel."

# --- Vérification du certificat ---
log_info "Informations du certificat :"
certbot certificates 2>/dev/null | grep -A5 "Certificate Name"

log_success "HTTPS activé sur https://${NEXTCLOUD_DOMAIN}"
log_info "Vérification : curl -I https://${NEXTCLOUD_DOMAIN}"
curl -sI "https://${NEXTCLOUD_DOMAIN}" | head -3 || log_warn "curl échoué (normal si DNS non propagé)"
