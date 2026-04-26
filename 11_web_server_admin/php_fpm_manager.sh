#!/usr/bin/env bash
# =============================================================================
# php_fpm_manager.sh — Manage PHP-FPM pools and PHP settings
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "PHP-FPM Manager"

# Detect PHP version and FPM service
PHP_VERSION=$(php -r "echo PHP_MAJOR_VERSION.'.'.PHP_MINOR_VERSION;" 2>/dev/null || true)
if [[ -z "$PHP_VERSION" ]]; then
  PHP_VERSION=$(prompt_input "PHP version (e.g. 8.2)" "8.1")
fi

PHP_FPM_CONF_DIR="/etc/php/${PHP_VERSION}/fpm"
POOL_DIR="${PHP_FPM_CONF_DIR}/pool.d"
PHP_INI="${PHP_FPM_CONF_DIR}/php.ini"
FPM_SERVICE="php${PHP_VERSION}-fpm"

log_info "PHP version: $PHP_VERSION | Pool dir: $POOL_DIR"

ACTION=$(menu "PHP-FPM Manager" \
  "Show PHP-FPM status" \
  "Show PHP info (CLI)" \
  "List pools" \
  "Create new pool" \
  "Edit PHP-FPM pool settings" \
  "Show error log" \
  "Change PHP ini settings" \
  "Reload PHP-FPM" \
  "Restart PHP-FPM")

case "$ACTION" in
  "Show PHP-FPM status")
    systemctl status "$FPM_SERVICE" --no-pager 2>/dev/null ;;

  "Show PHP info (CLI)")
    php -i 2>/dev/null | grep -E "version|memory_limit|upload_max|post_max|max_exec|disable_func|opcache" | \
      sed 's/^/  /' | head -30 ;;

  "List pools")
    ls "$POOL_DIR" 2>/dev/null | nl | sed 's/^/  /'
    for pool in "$POOL_DIR"/*.conf; do
      PNAME=$(grep '^\\[' "$pool" 2>/dev/null | head -1 | tr -d '[]')
      LISTEN=$(grep '^listen' "$pool" 2>/dev/null | head -1 | awk '{print $3}')
      PUSER=$(grep '^user' "$pool" 2>/dev/null | head -1 | awk '{print $3}')
      printf "  ${BOLD}%-20s${RESET} Listen: %-30s User: %s\n" "$PNAME" "$LISTEN" "$PUSER"
    done ;;

  "Create new pool")
    POOL_NAME=$(prompt_input "Pool name (e.g. mysite)")
    POOL_USER=$(prompt_input "Run as user" "www-data")
    POOL_GROUP=$(prompt_input "Run as group" "www-data")
    SOCKET_PATH=$(prompt_input "Socket path or port" "/run/php/php${PHP_VERSION}-fpm-${POOL_NAME}.sock")
    PM_MODE=$(prompt_input "Process manager (dynamic/static/ondemand)" "dynamic")
    PM_MAX=$(prompt_input "pm.max_children" "10")
    PM_START=$(prompt_input "pm.start_servers" "3")
    PM_MIN=$(prompt_input "pm.min_spare_servers" "2")
    PM_MAX_SPARE=$(prompt_input "pm.max_spare_servers" "5")

    POOL_FILE="${POOL_DIR}/${POOL_NAME}.conf"
    cat > "$POOL_FILE" <<EOF
[${POOL_NAME}]
user = ${POOL_USER}
group = ${POOL_GROUP}
listen = ${SOCKET_PATH}
listen.owner = ${POOL_USER}
listen.group = ${POOL_GROUP}
listen.mode = 0660
pm = ${PM_MODE}
pm.max_children = ${PM_MAX}
pm.start_servers = ${PM_START}
pm.min_spare_servers = ${PM_MIN}
pm.max_spare_servers = ${PM_MAX_SPARE}
pm.max_requests = 1000
php_admin_value[error_log] = /var/log/php${PHP_VERSION}-fpm-${POOL_NAME}.log
php_admin_flag[log_errors] = on
slowlog = /var/log/php${PHP_VERSION}-fpm-${POOL_NAME}-slow.log
request_slowlog_timeout = 5s
EOF
    log_success "Pool created: $POOL_FILE"
    systemctl reload "$FPM_SERVICE" && log_success "PHP-FPM reloaded." ;;

  "Edit PHP-FPM pool settings")
    ls "$POOL_DIR" | nl
    POOL=$(prompt_input "Pool config filename")
    ${EDITOR:-nano} "${POOL_DIR}/${POOL}" ;;

  "Show error log")
    PHP_ERROR_LOG=$(php -r "echo ini_get('error_log');" 2>/dev/null)
    [[ -z "$PHP_ERROR_LOG" ]] && PHP_ERROR_LOG="/var/log/php${PHP_VERSION}-fpm.log"
    LINES=$(prompt_input "Lines to show" "50")
    tail -"$LINES" "$PHP_ERROR_LOG" 2>/dev/null | sed 's/^/  /' || \
      journalctl -u "$FPM_SERVICE" -n "$LINES" --no-pager ;;

  "Change PHP ini settings")
    KEY=$(prompt_input "PHP ini key (e.g. memory_limit, upload_max_filesize)")
    VAL=$(prompt_input "New value (e.g. 256M, 100M)")
    backup_file "$PHP_INI"
    sed -i "s/^${KEY}.*=.*/${KEY} = ${VAL}/" "$PHP_INI"
    grep "${KEY}" "$PHP_INI" | sed 's/^/  /'
    systemctl reload "$FPM_SERVICE" && log_success "PHP-FPM reloaded with new $KEY = $VAL." ;;

  "Reload PHP-FPM")
    systemctl reload "$FPM_SERVICE" && log_success "PHP-FPM reloaded." ;;

  "Restart PHP-FPM")
    systemctl restart "$FPM_SERVICE" && log_success "PHP-FPM restarted." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
