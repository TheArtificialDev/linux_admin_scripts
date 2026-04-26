#!/usr/bin/env bash
# =============================================================================
# service_watchdog.sh — Monitor a service and auto-restart on failure with alerts
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Service Watchdog"

SERVICE=$(prompt_input "Service to watch (e.g. nginx, mysqld)")
INTERVAL=$(prompt_input "Check interval in seconds" "30")
MAX_RESTARTS=$(prompt_input "Max auto-restarts (0=unlimited)" "3")
ALERT_EMAIL=$(prompt_input "Alert email (leave blank to skip)" "")
SLACK_WEBHOOK=$(prompt_input "Slack webhook URL (leave blank to skip)" "")
LOG_FILE="/var/log/watchdog_${SERVICE}.log"

RESTART_COUNT=0
CONSECUTIVE_FAILS=0

send_alert() {
  local msg="$1"
  echo -e "${RED}[ALERT]${RESET} $msg"
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $msg" >> "$LOG_FILE"

  [[ -n "$ALERT_EMAIL" ]] && echo "$msg" | \
    mail -s "[WATCHDOG] $SERVICE on $(hostname)" "$ALERT_EMAIL" 2>/dev/null || true

  [[ -n "$SLACK_WEBHOOK" ]] && curl -s -X POST "$SLACK_WEBHOOK" \
    -H 'Content-type: application/json' \
    --data "{\"text\":\"[WATCHDOG] $msg\"}" &>/dev/null || true
}

is_running() {
  systemctl is-active --quiet "$SERVICE" 2>/dev/null || \
    pgrep -x "$SERVICE" &>/dev/null
}

log_info "Watching: ${BOLD}$SERVICE${RESET} | Interval: ${BOLD}${INTERVAL}s${RESET} | Max restarts: ${BOLD}$MAX_RESTARTS${RESET}"
log_info "Log: $LOG_FILE | Press Ctrl+C to stop."
separator

while true; do
  if is_running; then
    CONSECUTIVE_FAILS=0
    echo -e "[$(date '+%H:%M:%S')] ${GREEN}● $SERVICE is running${RESET}"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] OK" >> "$LOG_FILE"
  else
    (( CONSECUTIVE_FAILS++ ))
    send_alert "$SERVICE is DOWN (check #$CONSECUTIVE_FAILS)"

    if [[ "$MAX_RESTARTS" -eq 0 ]] || [[ "$RESTART_COUNT" -lt "$MAX_RESTARTS" ]]; then
      log_info "Attempting restart #$(( RESTART_COUNT + 1 ))..."
      if systemctl restart "$SERVICE" 2>/dev/null; then
        sleep 5
        if is_running; then
          log_success "$SERVICE restarted successfully."
          send_alert "$SERVICE restarted successfully (attempt $((RESTART_COUNT+1)))"
          (( RESTART_COUNT++ ))
          CONSECUTIVE_FAILS=0
        else
          send_alert "$SERVICE failed to start after restart attempt $((RESTART_COUNT+1))"
          (( RESTART_COUNT++ ))
        fi
      fi
    else
      send_alert "GIVING UP: $SERVICE has exceeded $MAX_RESTARTS restart attempts. Manual intervention required."
      log_error "Max restarts exceeded. Watchdog stopping."
      exit 1
    fi
  fi
  sleep "$INTERVAL"
done
