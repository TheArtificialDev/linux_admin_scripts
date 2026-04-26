#!/usr/bin/env bash
# =============================================================================
# apache_manager.sh — Apache vhost management, mod enable/disable, log check
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
APACHE_BIN=$(command -v apache2 || command -v httpd || true)
[[ -z "$APACHE_BIN" ]] && { log_error "Apache not found."; exit 1; }
APACHECTL=$(command -v apachectl || command -v apache2ctl || echo "$APACHE_BIN")

# Support both Debian (apache2) and RHEL (httpd)
if [[ "$APACHE_BIN" =~ apache2 ]]; then
  SITES_AVAILABLE="/etc/apache2/sites-available"
  SITES_ENABLED="/etc/apache2/sites-enabled"
  MODS_ENABLED_CMD="a2enmod"
  MODS_DISABLED_CMD="a2dismod"
  LOG_DIR="/var/log/apache2"
  SERVICE="apache2"
else
  SITES_AVAILABLE="/etc/httpd/conf.d"
  LOG_DIR="/var/log/httpd"
  SERVICE="httpd"
fi

log_header "Apache Manager"

ACTION=$(menu "Apache Manager" \
  "Show status" \
  "Test configuration" \
  "Reload Apache" \
  "Restart Apache" \
  "List virtual hosts" \
  "Create virtual host" \
  "Enable/disable virtual host" \
  "Enable module" \
  "Disable module" \
  "List loaded modules" \
  "View error log (tail)" \
  "View access log (tail)")

case "$ACTION" in
  "Show status")
    systemctl status "$SERVICE" --no-pager ;;

  "Test configuration")
    "$APACHECTL" -t 2>&1 && log_success "Configuration OK." || log_error "Configuration errors found!" ;;

  "Reload Apache")
    "$APACHECTL" -t 2>/dev/null && {
      systemctl reload "$SERVICE" && log_success "Apache reloaded (graceful)."
    } || { log_error "Config invalid."; "$APACHECTL" -t; } ;;

  "Restart Apache")
    confirm "Restart Apache?" "y" || exit 0
    systemctl restart "$SERVICE" && log_success "Apache restarted." ;;

  "List virtual hosts")
    "$APACHECTL" -S 2>&1 | sed 's/^/  /' ;;

  "Create virtual host")
    DOMAIN=$(prompt_input "Domain name")
    DOC_ROOT=$(prompt_input "Document root" "/var/www/${DOMAIN}/html")
    PORT=$(prompt_input "Listen port" "80")
    ADMIN_EMAIL=$(prompt_input "Admin email" "webmaster@${DOMAIN}")
    ENABLE_SSL=$(prompt_input "Add SSL block? [y/n]" "n")

    mkdir -p "$DOC_ROOT"
    echo "<h1>$DOMAIN works!</h1>" > "${DOC_ROOT}/index.html"

    VHOST_FILE="${SITES_AVAILABLE}/${DOMAIN}.conf"
    cat > "$VHOST_FILE" <<EOF
<VirtualHost *:${PORT}>
    ServerName ${DOMAIN}
    ServerAlias www.${DOMAIN}
    ServerAdmin ${ADMIN_EMAIL}
    DocumentRoot ${DOC_ROOT}

    <Directory ${DOC_ROOT}>
        AllowOverride All
        Require all granted
        Options -Indexes +FollowSymLinks
    </Directory>

    ErrorLog  ${LOG_DIR}/${DOMAIN}.error.log
    CustomLog ${LOG_DIR}/${DOMAIN}.access.log combined

    # Security headers
    Header always set X-Frame-Options "SAMEORIGIN"
    Header always set X-Content-Type-Options "nosniff"
</VirtualHost>
EOF

    if [[ "$ENABLE_SSL" =~ ^[Yy]$ ]]; then
      CERT=$(prompt_input "SSL cert path")
      KEY=$(prompt_input "SSL key path")
      cat >> "$VHOST_FILE" <<EOF

<VirtualHost *:443>
    ServerName ${DOMAIN}
    ServerAlias www.${DOMAIN}
    DocumentRoot ${DOC_ROOT}

    SSLEngine on
    SSLCertificateFile ${CERT}
    SSLCertificateKeyFile ${KEY}

    Header always set Strict-Transport-Security "max-age=63072000; includeSubDomains"

    ErrorLog  ${LOG_DIR}/${DOMAIN}.ssl.error.log
    CustomLog ${LOG_DIR}/${DOMAIN}.ssl.access.log combined
</VirtualHost>
EOF
    fi

    log_success "Virtual host file: $VHOST_FILE"
    if command -v a2ensite &>/dev/null; then
      confirm "Enable this site now?" "y" && a2ensite "${DOMAIN}.conf" && \
        "$APACHECTL" -t && systemctl reload "$SERVICE" && log_success "$DOMAIN enabled."
    fi ;;

  "Enable/disable virtual host")
    if command -v a2ensite &>/dev/null; then
      ls "$SITES_AVAILABLE" | nl
      SITE=$(prompt_input "Site filename")
      TOGGLE=$(menu "Action" "Enable" "Disable")
      [[ "$TOGGLE" == "Enable" ]] && a2ensite "$SITE" || a2dissite "$SITE"
      systemctl reload "$SERVICE"
      log_success "Site $SITE ${TOGGLE,,}d."
    else
      log_info "Move/remove the .conf file in $SITES_AVAILABLE to enable/disable."
    fi ;;

  "Enable module")
    command -v a2enmod &>/dev/null || { log_error "a2enmod not found (Debian only)"; exit 1; }
    MOD=$(prompt_input "Module name (e.g. ssl, rewrite, headers)")
    a2enmod "$MOD" && systemctl reload "$SERVICE" && log_success "Module '$MOD' enabled." ;;

  "Disable module")
    command -v a2dismod &>/dev/null || { log_error "a2dismod not found"; exit 1; }
    MOD=$(prompt_input "Module to disable")
    a2dismod "$MOD" && systemctl reload "$SERVICE" && log_success "Module '$MOD' disabled." ;;

  "List loaded modules")
    "$APACHECTL" -M 2>&1 | sort | sed 's/^/  /' ;;

  "View error log (tail)")
    DOMAIN=$(prompt_input "Domain (blank for default)" "")
    LOG="${LOG_DIR}/${DOMAIN:+${DOMAIN}.}error.log"
    [[ ! -f "$LOG" ]] && LOG="${LOG_DIR}/error.log" && [[ ! -f "$LOG" ]] && LOG="${LOG_DIR}/error_log"
    tail -f "$LOG" ;;

  "View access log (tail)")
    DOMAIN=$(prompt_input "Domain (blank for default)" "")
    LOG="${LOG_DIR}/${DOMAIN:+${DOMAIN}.}access.log"
    [[ ! -f "$LOG" ]] && LOG="${LOG_DIR}/access.log" && [[ ! -f "$LOG" ]] && LOG="${LOG_DIR}/access_log"
    tail -f "$LOG" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
