#!/usr/bin/env bash
# =============================================================================
# service_manager.sh — Start/stop/restart/reload services with status check
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Service Manager"

SERVICE="${1:-}"
[[ -z "$SERVICE" ]] && SERVICE=$(prompt_input "Service name (e.g. nginx, sshd, mysql)")
require_var "Service name" "$SERVICE"

# Show current status first
log_step "Current status of $SERVICE"
if command -v systemctl &>/dev/null; then
  systemctl status "$SERVICE" --no-pager 2>/dev/null || true
else
  service "$SERVICE" status 2>/dev/null || true
fi

separator

ACTION=$(menu "Action for $SERVICE" \
  "Start" "Stop" "Restart" "Reload" \
  "Enable (start on boot)" "Disable (don't start on boot)" \
  "Mask (completely prevent starting)" "Unmask" \
  "Show recent logs (journalctl)")

run_systemctl() {
  if command -v systemctl &>/dev/null; then
    systemctl "$1" "$SERVICE"
  else
    service "$SERVICE" "$1"
  fi
}

case "$ACTION" in
  "Start")   run_systemctl start   && log_success "$SERVICE started." ;;
  "Stop")    run_systemctl stop    && log_success "$SERVICE stopped." ;;
  "Restart") run_systemctl restart && log_success "$SERVICE restarted." ;;
  "Reload")  run_systemctl reload  && log_success "$SERVICE reloaded." ;;
  "Enable (start on boot)")
    systemctl enable "$SERVICE" && log_success "$SERVICE enabled." ;;
  "Disable (don't start on boot)")
    systemctl disable "$SERVICE" && log_success "$SERVICE disabled." ;;
  "Mask (completely prevent starting)")
    require_root
    systemctl mask "$SERVICE" && log_warn "$SERVICE masked (cannot start until unmasked)." ;;
  "Unmask")
    require_root
    systemctl unmask "$SERVICE" && log_success "$SERVICE unmasked." ;;
  "Show recent logs (journalctl)")
    LINES=$(prompt_input "Number of lines" "50")
    journalctl -u "$SERVICE" -n "$LINES" --no-pager 2>/dev/null || \
      tail -"$LINES" /var/log/"$SERVICE".log 2>/dev/null || true ;;
  exit) log_info "Aborted."; exit 0 ;;
esac

separator
log_step "Updated status"
systemctl status "$SERVICE" --no-pager 2>/dev/null || true
