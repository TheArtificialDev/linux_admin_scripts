#!/usr/bin/env bash
# =============================================================================
# process_monitor.sh — Watch a process; alert and optionally restart if it dies
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Process Monitor"

PROC_NAME=$(prompt_input "Process name or command to monitor (e.g. nginx, mysqld)")
INTERVAL=$(prompt_input "Check interval in seconds" "10")
MAX_RESTARTS=$(prompt_input "Max restart attempts (0 = unlimited)" "5")
RESTART_CMD=$(prompt_input "Restart command (leave blank for no auto-restart)" "")
ALERT_EMAIL=$(prompt_input "Alert email (leave blank to skip)" "")

LOG_FILE="/var/log/process_monitor_${PROC_NAME}.log"
RESTART_COUNT=0
START_TIME=$(date '+%Y-%m-%d %H:%M:%S')

log_info "Monitoring: ${BOLD}$PROC_NAME${RESET}"
log_info "Interval  : ${BOLD}${INTERVAL}s${RESET}"
log_info "Log file  : ${BOLD}$LOG_FILE${RESET}"
log_info "Press Ctrl+C to stop monitoring."
separator

alert() {
  local msg="$1"
  echo -e "${RED}[ALERT]${RESET} $msg"
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] ALERT: $msg" >> "$LOG_FILE"
  if [[ -n "$ALERT_EMAIL" ]]; then
    echo "Process monitor alert: $msg" | mail -s "[ALERT] $PROC_NAME down on $(hostname)" "$ALERT_EMAIL" 2>/dev/null || true
  fi
}

while true; do
  if pgrep -x "$PROC_NAME" &>/dev/null || pgrep -f "$PROC_NAME" &>/dev/null; then
    PID=$(pgrep -x "$PROC_NAME" 2>/dev/null || pgrep -f "$PROC_NAME" 2>/dev/null | head -1)
    CPU=$(ps -p "$PID" -o pcpu= 2>/dev/null | tr -d ' ')
    MEM=$(ps -p "$PID" -o pmem= 2>/dev/null | tr -d ' ')
    echo -e "[$(date '+%H:%M:%S')] ${GREEN}●${RESET} ${BOLD}$PROC_NAME${RESET} PID=${DIM}$PID${RESET} CPU=${YELLOW}${CPU}%${RESET} MEM=${CYAN}${MEM}%${RESET}"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] RUNNING PID=$PID CPU=${CPU}% MEM=${MEM}%" >> "$LOG_FILE"
    RESTART_COUNT=0
  else
    alert "$PROC_NAME is NOT running!"

    if [[ -n "$RESTART_CMD" ]]; then
      if [[ "$MAX_RESTARTS" -eq 0 ]] || [[ "$RESTART_COUNT" -lt "$MAX_RESTARTS" ]]; then
        log_info "Attempting restart: $RESTART_CMD"
        eval "$RESTART_CMD" &
        sleep 3
        if pgrep -x "$PROC_NAME" &>/dev/null || pgrep -f "$PROC_NAME" &>/dev/null; then
          log_success "$PROC_NAME restarted successfully."
          echo "[$(date '+%Y-%m-%d %H:%M:%S')] RESTARTED attempt $((RESTART_COUNT+1))" >> "$LOG_FILE"
        else
          log_error "Restart failed."
        fi
        (( RESTART_COUNT++ ))
      else
        alert "Max restart attempts ($MAX_RESTARTS) reached. Giving up."
        break
      fi
    fi
  fi
  sleep "$INTERVAL"
done
