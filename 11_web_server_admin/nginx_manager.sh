#!/usr/bin/env bash
# =============================================================================
# nginx_manager.sh — Nginx vhost management, test config, reload, log check
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
check_deps nginx

log_header "Nginx Manager"

NGINX_CONF_DIR="/etc/nginx"
SITES_AVAILABLE="${NGINX_CONF_DIR}/sites-available"
SITES_ENABLED="${NGINX_CONF_DIR}/sites-enabled"
# Support conf.d style (CentOS/RHEL)
[[ ! -d "$SITES_AVAILABLE" ]] && SITES_AVAILABLE="${NGINX_CONF_DIR}/conf.d"

ACTION=$(menu "Nginx Manager" \
  "Show status" \
  "Test configuration" \
  "Reload nginx" \
  "Restart nginx" \
  "List virtual hosts" \
  "Create virtual host" \
  "Enable virtual host" \
  "Disable virtual host" \
  "View access log (tail)" \
  "View error log (tail)" \
  "Check nginx version and modules")

case "$ACTION" in
  "Show status")
    systemctl status nginx --no-pager 2>/dev/null || service nginx status ;;

  "Test configuration")
    log_step "Testing nginx configuration..."
    nginx -t 2>&1 && log_success "Configuration is valid." || log_error "Configuration has errors!" ;;

  "Reload nginx")
    nginx -t 2>/dev/null && {
      systemctl reload nginx 2>/dev/null || service nginx reload
      log_success "nginx reloaded (graceful — no downtime)."
    } || { log_error "Config invalid. Reload aborted."; nginx -t; } ;;

  "Restart nginx")
    confirm "Restart nginx? (brief service interruption)" "y" || exit 0
    systemctl restart nginx 2>/dev/null || service nginx restart
    log_success "nginx restarted." ;;

  "List virtual hosts")
    log_step "sites-available"
    ls "$SITES_AVAILABLE" 2>/dev/null | nl | sed 's/^/  /'
    log_step "sites-enabled (active)"
    ls -la "$SITES_ENABLED" 2>/dev/null | grep -v "^total" | sed 's/^/  /' ;;

  "Create virtual host")
    DOMAIN=$(prompt_input "Domain name (e.g. mysite.com)")
    DOC_ROOT=$(prompt_input "Document root" "/var/www/${DOMAIN}/html")
    PORT=$(prompt_input "Listen port" "80")
    ENABLE_SSL=$(prompt_input "Enable HTTPS (requires cert)? [y/n]" "n")
    ADMIN_EMAIL=$(prompt_input "Admin email (for Server Signature)" "admin@${DOMAIN}")

    mkdir -p "$DOC_ROOT"
    echo "<h1>$DOMAIN is working!</h1>" > "${DOC_ROOT}/index.html"

    VHOST_FILE="${SITES_AVAILABLE}/${DOMAIN}.conf"
    cat > "$VHOST_FILE" <<EOF
server {
    listen ${PORT};
    listen [::]:${PORT};
    server_name ${DOMAIN} www.${DOMAIN};
    root ${DOC_ROOT};
    index index.html index.php;

    access_log /var/log/nginx/${DOMAIN}.access.log;
    error_log  /var/log/nginx/${DOMAIN}.error.log warn;

    location / {
        try_files \$uri \$uri/ =404;
    }

    location ~* \.(jpg|jpeg|png|gif|ico|css|js|svg|woff2)$ {
        expires 30d;
        add_header Cache-Control "public, immutable";
    }
}
EOF

    if [[ "$ENABLE_SSL" =~ ^[Yy]$ ]]; then
      CERT=$(prompt_input "SSL cert path")
      KEY=$(prompt_input "SSL key path")
      cat >> "$VHOST_FILE" <<EOF

server {
    listen 443 ssl http2;
    listen [::]:443 ssl http2;
    server_name ${DOMAIN} www.${DOMAIN};
    root ${DOC_ROOT};
    index index.html;

    ssl_certificate ${CERT};
    ssl_certificate_key ${KEY};
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers ECDHE-RSA-AES256-GCM-SHA512:DHE-RSA-AES256-GCM-SHA512;
    ssl_prefer_server_ciphers off;

    add_header Strict-Transport-Security "max-age=63072000" always;
    add_header X-Frame-Options DENY;
    add_header X-Content-Type-Options nosniff;

    access_log /var/log/nginx/${DOMAIN}.ssl.access.log;
    error_log  /var/log/nginx/${DOMAIN}.ssl.error.log;
}
EOF
    fi

    log_success "Virtual host created: $VHOST_FILE"

    if confirm "Enable this virtual host now?"; then
      ln -sf "$VHOST_FILE" "${SITES_ENABLED}/${DOMAIN}.conf" 2>/dev/null || true
      nginx -t && systemctl reload nginx && log_success "$DOMAIN is live!"
    fi ;;

  "Enable virtual host")
    ls "$SITES_AVAILABLE" | nl
    VHOST=$(prompt_input "Virtual host filename (in sites-available)")
    ln -sf "${SITES_AVAILABLE}/${VHOST}" "${SITES_ENABLED}/${VHOST}"
    nginx -t && systemctl reload nginx && log_success "$VHOST enabled." ;;

  "Disable virtual host")
    ls "$SITES_ENABLED" | nl
    VHOST=$(prompt_input "Virtual host to disable")
    rm -f "${SITES_ENABLED}/${VHOST}"
    systemctl reload nginx 2>/dev/null
    log_success "$VHOST disabled." ;;

  "View access log (tail)")
    DOMAIN=$(prompt_input "Domain (or blank for default)" "")
    LOG_FILE="/var/log/nginx/${DOMAIN:+${DOMAIN}.}access.log"
    [[ ! -f "$LOG_FILE" ]] && LOG_FILE="/var/log/nginx/access.log"
    tail -f "$LOG_FILE" ;;

  "View error log (tail)")
    DOMAIN=$(prompt_input "Domain (or blank for default)" "")
    LOG_FILE="/var/log/nginx/${DOMAIN:+${DOMAIN}.}error.log"
    [[ ! -f "$LOG_FILE" ]] && LOG_FILE="/var/log/nginx/error.log"
    tail -f "$LOG_FILE" ;;

  "Check nginx version and modules")
    nginx -V 2>&1 ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
