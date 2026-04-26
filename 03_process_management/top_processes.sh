#!/usr/bin/env bash
# =============================================================================
# top_processes.sh — Show top N processes by CPU/memory with kill option
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Top Processes"

SORT_BY=$(menu "Sort by" "CPU usage" "Memory usage" "Both (snapshot)")
TOP_N=$(prompt_input "Show top N processes" "15")

show_top() {
  local sort_col="$1"
  ps aux --sort=-"$sort_col" | head -n $(( TOP_N + 1 )) | \
    awk 'NR==1{printf "\033[1m%-8s %-6s %-6s %-6s %-8s %s\033[0m\n","USER","PID","CPU%","MEM%","VSZ","COMMAND"} NR>1{printf "%-8s %-6s \033[33m%-6s\033[0m \033[36m%-6s\033[0m %-8s %s\n",$1,$2,$3,$4,$5,$11}'
}

case "$SORT_BY" in
  "CPU usage")
    log_step "Top $TOP_N processes by CPU"
    show_top pcpu ;;

  "Memory usage")
    log_step "Top $TOP_N processes by Memory"
    show_top pmem ;;

  "Both (snapshot)")
    log_step "Top $TOP_N by CPU"
    show_top pcpu
    separator
    log_step "Top $TOP_N by Memory"
    show_top pmem ;;

  exit) exit 0 ;;
esac

separator
echo ""
if confirm "Kill a process from this list?"; then
  PID=$(prompt_input "Enter PID to kill")
  if ! [[ "$PID" =~ ^[0-9]+$ ]]; then log_error "Invalid PID."; exit 1; fi

  PROC_NAME=$(ps -p "$PID" -o comm= 2>/dev/null || echo "unknown")
  echo -e "  Process: ${BOLD}$PROC_NAME${RESET} (PID $PID)"

  SIG=$(menu "Signal to send" "SIGTERM (graceful)" "SIGKILL (force)" "SIGHUP (reload)")
  case "$SIG" in
    "SIGTERM (graceful)") kill -15 "$PID" && log_success "SIGTERM sent to $PID" ;;
    "SIGKILL (force)")    kill -9 "$PID"  && log_success "SIGKILL sent to $PID" ;;
    "SIGHUP (reload)")    kill -1 "$PID"  && log_success "SIGHUP sent to $PID" ;;
    exit) exit 0 ;;
  esac
fi
