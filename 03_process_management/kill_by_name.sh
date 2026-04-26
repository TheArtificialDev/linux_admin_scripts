#!/usr/bin/env bash
# =============================================================================
# kill_by_name.sh — Find and kill processes by name with confirmation
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Kill Process by Name"

PROC_NAME=$(prompt_input "Process name / pattern to search")
require_var "Process name" "$PROC_NAME"

log_step "Matching processes"
MATCHES=$(pgrep -a -f "$PROC_NAME" 2>/dev/null || true)

if [[ -z "$MATCHES" ]]; then
  log_info "No processes found matching: $PROC_NAME"
  exit 0
fi

echo ""
printf "  ${BOLD}%-8s %s${RESET}\n" "PID" "COMMAND"
separator
echo "$MATCHES" | while IFS= read -r line; do
  PID=$(echo "$line" | awk '{print $1}')
  CMD=$(echo "$line" | cut -d' ' -f2-)
  USER=$(ps -o user= -p "$PID" 2>/dev/null | tr -d ' ')
  printf "  ${CYAN}%-8s${RESET} [${DIM}%s${RESET}] %s\n" "$PID" "$USER" "$CMD"
done
separator

TOTAL=$(echo "$MATCHES" | wc -l)

ACTION=$(menu "Kill options" \
  "Kill all matches (SIGTERM)" \
  "Kill all matches (SIGKILL)" \
  "Kill specific PID" \
  "Abort")

case "$ACTION" in
  "Kill all matches (SIGTERM)")
    echo "$MATCHES" | awk '{print $1}' | while read -r pid; do
      kill -15 "$pid" 2>/dev/null && echo -e "  ${YELLOW}SIGTERM${RESET} → $pid" || true
    done
    log_success "SIGTERM sent to $TOTAL process(es)." ;;

  "Kill all matches (SIGKILL)")
    log_warn "SIGKILL cannot be caught or ignored — the process will die immediately."
    confirm "Proceed with SIGKILL on $TOTAL process(es)?" "n" || exit 0
    echo "$MATCHES" | awk '{print $1}' | while read -r pid; do
      kill -9 "$pid" 2>/dev/null && echo -e "  ${RED}SIGKILL${RESET} → $pid" || true
    done
    log_success "SIGKILL sent to $TOTAL process(es)." ;;

  "Kill specific PID")
    PID=$(prompt_input "PID to kill")
    SIG=$(menu "Signal" "SIGTERM (15)" "SIGKILL (9)" "SIGHUP (1)" "SIGUSR1 (10)")
    case "$SIG" in
      "SIGTERM (15)") kill -15 "$PID" ;;
      "SIGKILL (9)")  kill -9  "$PID" ;;
      "SIGHUP (1)")   kill -1  "$PID" ;;
      "SIGUSR1 (10)") kill -10 "$PID" ;;
      exit) exit 0 ;;
    esac
    log_success "Signal sent to PID $PID." ;;

  "Abort"|exit) log_info "Aborted."; exit 0 ;;
esac
