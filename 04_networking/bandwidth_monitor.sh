#!/usr/bin/env bash
# =============================================================================
# bandwidth_monitor.sh — Real-time interface bandwidth usage
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

check_deps awk

log_header "Bandwidth Monitor"

IFACE=$(prompt_input "Network interface (e.g. eth0, ens33, blank for all)" "")
INTERVAL=$(prompt_input "Refresh interval in seconds" "2")
DURATION=$(prompt_input "Monitor for how long (seconds, 0=until Ctrl+C)" "0")

if [[ -z "$IFACE" ]]; then
  IFACE=$(ip route get 8.8.8.8 2>/dev/null | awk '{for(i=1;i<=NF;i++) if ($i=="dev") print $(i+1)}' | head -1)
  log_info "Auto-detected interface: $IFACE"
fi

[[ ! -d "/sys/class/net/$IFACE" ]] && { log_error "Interface '$IFACE' not found."; exit 1; }

read_bytes() {
  cat "/sys/class/net/$IFACE/statistics/${1}_bytes" 2>/dev/null || echo 0
}

format_rate() {
  local bytes=$1
  if   (( bytes >= 1048576 )); then printf "%.2f MB/s" "$(echo "scale=2; $bytes/1048576" | bc)"
  elif (( bytes >= 1024    )); then printf "%.2f KB/s" "$(echo "scale=2; $bytes/1024" | bc)"
  else printf "%d B/s" "$bytes"; fi
}

log_info "Monitoring ${BOLD}$IFACE${RESET} — press Ctrl+C to stop"
separator

START_TIME=$(date +%s)
PREV_RX=$(read_bytes rx)
PREV_TX=$(read_bytes tx)

while true; do
  sleep "$INTERVAL"
  CURR_RX=$(read_bytes rx)
  CURR_TX=$(read_bytes tx)

  RX_RATE=$(( (CURR_RX - PREV_RX) / INTERVAL ))
  TX_RATE=$(( (CURR_TX - PREV_TX) / INTERVAL ))
  TOTAL_RX=$(numfmt --to=iec "$CURR_RX" 2>/dev/null || echo "${CURR_RX}B")
  TOTAL_TX=$(numfmt --to=iec "$CURR_TX" 2>/dev/null || echo "${CURR_TX}B")

  printf "\r[%s] ${CYAN}↓${RESET} %-15s  ${GREEN}↑${RESET} %-15s  ${DIM}Total RX: %-10s TX: %s${RESET}" \
    "$(date '+%H:%M:%S')" \
    "$(format_rate "$RX_RATE")" \
    "$(format_rate "$TX_RATE")" \
    "$TOTAL_RX" "$TOTAL_TX"

  PREV_RX=$CURR_RX
  PREV_TX=$CURR_TX

  if [[ "$DURATION" -gt 0 ]]; then
    ELAPSED=$(( $(date +%s) - START_TIME ))
    (( ELAPSED >= DURATION )) && break
  fi
done

echo ""
log_success "Monitoring complete."
