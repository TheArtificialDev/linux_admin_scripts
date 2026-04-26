#!/usr/bin/env bash
# =============================================================================
# log_rotate_setup.sh — Configure logrotate for custom log files
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Log Rotate Setup"

ACTION=$(menu "logrotate" \
  "Create logrotate config for a log file" \
  "Test logrotate config" \
  "Force rotate now" \
  "Show logrotate status" \
  "List existing configs" \
  "Global logrotate settings")

LOGROTATE_DIR="/etc/logrotate.d"

case "$ACTION" in
  "Create logrotate config for a log file")
    LOG_FILE=$(prompt_input "Full path to log file (e.g. /var/log/myapp.log)")
    CONFIG_NAME=$(prompt_input "Config name (no spaces)" "$(basename "$LOG_FILE" .log)")
    FREQUENCY=$(menu "Rotation frequency" "daily" "weekly" "monthly")
    KEEP=$(prompt_input "Keep this many rotated logs" "14")
    COMPRESS=$(prompt_input "Compress rotated logs? [y/n]" "y")
    DELAY_COMPRESS=$(prompt_input "Delay compression by 1 rotation? [y/n]" "y")
    MISSING_OK=$(prompt_input "OK if log file missing? [y/n]" "y")
    CREATE=$(prompt_input "Create new log file after rotate? [y/n]" "y")
    CREATE_PERMS=$(prompt_input "New file permissions (e.g. 640)" "640")
    CREATE_OWNER=$(prompt_input "New file owner (user:group, e.g. www-data:www-data)" "root:root")
    POST_ROTATE=$(prompt_input "Post-rotate command (e.g. 'systemctl reload nginx', leave blank)" "")
    SHRED=$(prompt_input "Shred (secure delete) instead of unlink? [y/n]" "n")

    CONFIG_FILE="${LOGROTATE_DIR}/${CONFIG_NAME}"
    cat > "$CONFIG_FILE" <<EOF
${LOG_FILE} {
    ${FREQUENCY}
    rotate ${KEEP}
    $(  [[ "$COMPRESS" =~ ^[Yy]$ ]] && echo "compress")
    $([[ "$DELAY_COMPRESS" =~ ^[Yy]$ ]] && echo "delaycompress")
    $([[ "$MISSING_OK" =~ ^[Yy]$ ]] && echo "missingok")
    notifempty
    $([[ "$CREATE" =~ ^[Yy]$ ]] && echo "create ${CREATE_PERMS} ${CREATE_OWNER}")
    $([[ "$SHRED" =~ ^[Yy]$ ]] && echo "shred")
    $(  [[ -n "$POST_ROTATE" ]] && printf "postrotate\n        ${POST_ROTATE}\n    endscript")
}
EOF
    log_success "logrotate config created: $CONFIG_FILE"
    cat "$CONFIG_FILE"
    logrotate -d "$CONFIG_FILE" 2>&1 | head -20 && log_success "Config validates OK." ;;

  "Test logrotate config")
    CONFIG=$(prompt_input "Config file to test (or leave blank for all)")
    if [[ -n "$CONFIG" ]]; then
      logrotate -d "$CONFIG" 2>&1 | head -40
    else
      logrotate -d /etc/logrotate.conf 2>&1 | head -40
    fi ;;

  "Force rotate now")
    CONFIG=$(prompt_input "Config file to force rotate")
    logrotate -f "${CONFIG:-/etc/logrotate.conf}"
    log_success "Rotation forced." ;;

  "Show logrotate status")
    LOGROTATE_STATUS="/var/lib/logrotate/status"
    [[ -f "$LOGROTATE_STATUS" ]] || LOGROTATE_STATUS="/var/lib/logrotate.status"
    if [[ -f "$LOGROTATE_STATUS" ]]; then
      cat "$LOGROTATE_STATUS" | sed 's/^/  /'
    else
      log_warn "No logrotate status file found."
    fi ;;

  "List existing configs")
    ls -la "$LOGROTATE_DIR"/ | tail -n +2 | sed 's/^/  /' ;;

  "Global logrotate settings")
    cat /etc/logrotate.conf | sed 's/^/  /' ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
