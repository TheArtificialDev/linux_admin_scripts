#!/usr/bin/env bash
# =============================================================================
# lets_encrypt_setup.sh — Obtain and auto-renew Let's Encrypt certificates
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Let's Encrypt Setup (Certbot)"

install_certbot() {
  if ! command -v certbot &>/dev/null; then
    detect_distro
    log_info "Installing certbot..."
    if [[ "$PKG_MGR" == "apt" ]]; then
      apt-get install -y certbot python3-certbot-nginx python3-certbot-apache 2>/dev/null || \
        snap install --classic certbot && ln -sf /snap/bin/certbot /usr/bin/certbot
    else
      dnf install -y certbot python3-certbot-nginx 2>/dev/null || \
        yum install -y certbot python3-certbot-nginx
    fi
    log_success "certbot installed."
  fi
}

ACTION=$(menu "Let's Encrypt" \
  "Obtain certificate (Nginx)" \
  "Obtain certificate (Apache)" \
  "Obtain certificate (standalone)" \
  "Obtain wildcard certificate (DNS)" \
  "List certificates" \
  "Renew all certificates" \
  "Test renewal (dry-run)" \
  "Revoke certificate" \
  "Setup auto-renewal timer" \
  "Show certificate details")

case "$ACTION" in
  "Obtain certificate (Nginx)")
    install_certbot
    DOMAIN=$(prompt_input "Domain(s) space-separated")
    EMAIL=$(prompt_input "Email for expiry notices")
    DOMAIN_ARGS=""
    for d in $DOMAIN; do DOMAIN_ARGS="$DOMAIN_ARGS -d $d"; done
    certbot --nginx -m "$EMAIL" --agree-tos --non-interactive $DOMAIN_ARGS
    log_success "Certificate obtained and Nginx configured." ;;

  "Obtain certificate (Apache)")
    install_certbot
    DOMAIN=$(prompt_input "Domain(s) space-separated")
    EMAIL=$(prompt_input "Email")
    DOMAIN_ARGS=""
    for d in $DOMAIN; do DOMAIN_ARGS="$DOMAIN_ARGS -d $d"; done
    certbot --apache -m "$EMAIL" --agree-tos --non-interactive $DOMAIN_ARGS
    log_success "Certificate obtained and Apache configured." ;;

  "Obtain certificate (standalone)")
    install_certbot
    DOMAIN=$(prompt_input "Domain")
    EMAIL=$(prompt_input "Email")
    log_warn "Standalone mode stops any service on port 80 temporarily."
    certbot certonly --standalone -d "$DOMAIN" -m "$EMAIL" --agree-tos --non-interactive
    log_success "Certificate saved in /etc/letsencrypt/live/$DOMAIN/" ;;

  "Obtain wildcard certificate (DNS)")
    install_certbot
    DOMAIN=$(prompt_input "Base domain (e.g. example.com)")
    EMAIL=$(prompt_input "Email")
    log_info "DNS challenge requires you to create a TXT record in your DNS."
    certbot certonly --manual --preferred-challenges=dns \
      -d "$DOMAIN" -d "*.${DOMAIN}" -m "$EMAIL" --agree-tos
    log_success "Wildcard certificate obtained." ;;

  "List certificates")
    install_certbot
    certbot certificates 2>/dev/null ;;

  "Renew all certificates")
    install_certbot
    certbot renew --non-interactive
    log_success "Renewal complete." ;;

  "Test renewal (dry-run)")
    install_certbot
    certbot renew --dry-run --non-interactive && log_success "Dry-run successful." ;;

  "Revoke certificate")
    DOMAIN=$(prompt_input "Domain to revoke")
    CERT_PATH="/etc/letsencrypt/live/${DOMAIN}/cert.pem"
    [[ ! -f "$CERT_PATH" ]] && { log_error "Certificate not found: $CERT_PATH"; exit 1; }
    certbot revoke --cert-path "$CERT_PATH" --reason keycompromise
    log_success "Certificate revoked." ;;

  "Setup auto-renewal timer")
    if systemctl is-active snap.certbot.renew.timer &>/dev/null || \
       systemctl is-active certbot.timer &>/dev/null; then
      log_success "Auto-renewal timer already active."
    else
      CRON_ENTRY="0 0,12 * * * root certbot renew --quiet --post-hook 'systemctl reload nginx apache2 2>/dev/null || true'"
      echo "$CRON_ENTRY" > /etc/cron.d/certbot-renew
      log_success "Auto-renewal cron added: /etc/cron.d/certbot-renew"
    fi ;;

  "Show certificate details")
    DOMAIN=$(prompt_input "Domain")
    CERT="/etc/letsencrypt/live/${DOMAIN}/fullchain.pem"
    [[ ! -f "$CERT" ]] && { log_error "Certificate not found for $DOMAIN"; exit 1; }
    openssl x509 -in "$CERT" -noout -text | grep -E "Subject:|Issuer:|Not Before|Not After|DNS:" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
