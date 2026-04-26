#!/usr/bin/env bash
# =============================================================================
# resource_usage_tracker.sh — Log CPU/RAM/disk over time to CSV for trending
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Resource Usage Tracker"

CSV=$(prompt_input "Output CSV file" "/var/log/resource_usage.csv")
INTERVAL=$(prompt_input "Sample interval in seconds" "60")
DURATION=$(prompt_input "Track for how long (seconds, 0=until Ctrl+C)" "0")
ALERT_CPU=$(prompt_input "Alert if CPU% exceeds (0=no alert)" "90")
ALERT_MEM=$(prompt_input "Alert if MEM% exceeds (0=no alert)" "90")
ALERT_DISK=$(prompt_input "Alert disk mount to watch (leave blank to skip)" "/")
ALERT_DISK_PCT=$(prompt_input "Alert if disk% exceeds" "85")

# Write CSV header if new file
if [[ ! -f "$CSV" ]]; then
  echo "timestamp,cpu_pct,mem_pct,mem_used_mb,mem_total_mb,swap_pct,load_1m,load_5m,load_15m,disk_pct" > "$CSV"
fi

log_info "Logging to: ${BOLD}$CSV${RESET} every ${INTERVAL}s — press Ctrl+C to stop"
separator

START_TIME=$(date +%s)

while true; do
  TS=$(date '+%Y-%m-%d %H:%M:%S')

  # CPU (from /proc/stat delta)
  CPU_LINE1=$(grep '^cpu ' /proc/stat)
  sleep 1
  CPU_LINE2=$(grep '^cpu ' /proc/stat)
  IDLE1=$(echo "$CPU_LINE1" | awk '{print $5}')
  TOTAL1=$(echo "$CPU_LINE1" | awk '{s=0; for(i=2;i<=NF;i++) s+=$i; print s}')
  IDLE2=$(echo "$CPU_LINE2" | awk '{print $5}')
  TOTAL2=$(echo "$CPU_LINE2" | awk '{s=0; for(i=2;i<=NF;i++) s+=$i; print s}')
  CPU_PCT=$(( (TOTAL2 - TOTAL1 - IDLE2 + IDLE1) * 100 / (TOTAL2 - TOTAL1) ))

  # Memory
  MEM_TOTAL=$(grep MemTotal /proc/meminfo | awk '{print $2}')
  MEM_AVAIL=$(grep MemAvailable /proc/meminfo | awk '{print $2}')
  MEM_USED=$(( MEM_TOTAL - MEM_AVAIL ))
  MEM_PCT=$(( MEM_USED * 100 / MEM_TOTAL ))
  MEM_USED_MB=$(( MEM_USED / 1024 ))
  MEM_TOTAL_MB=$(( MEM_TOTAL / 1024 ))
  SWAP_TOTAL=$(grep SwapTotal /proc/meminfo | awk '{print $2}')
  SWAP_FREE=$(grep SwapFree /proc/meminfo | awk '{print $2}')
  SWAP_PCT=0
  [[ "$SWAP_TOTAL" -gt 0 ]] && SWAP_PCT=$(( (SWAP_TOTAL - SWAP_FREE) * 100 / SWAP_TOTAL ))

  # Load
  read -r LOAD1 LOAD5 LOAD15 _ < /proc/loadavg

  # Disk
  DISK_PCT=0
  [[ -n "$ALERT_DISK" ]] && DISK_PCT=$(df "$ALERT_DISK" 2>/dev/null | tail -1 | awk '{gsub(/%/,""); print $5}')

  # Log to CSV
  echo "${TS},${CPU_PCT},${MEM_PCT},${MEM_USED_MB},${MEM_TOTAL_MB},${SWAP_PCT},${LOAD1},${LOAD5},${LOAD15},${DISK_PCT}" >> "$CSV"

  # Display
  printf "\r[%s] CPU: ${YELLOW}%3d%%${RESET}  MEM: ${CYAN}%3d%%${RESET}  Swap: %3d%%  Load: %s  Disk(%s): %d%%  " \
    "$TS" "$CPU_PCT" "$MEM_PCT" "$SWAP_PCT" "$LOAD1" "${ALERT_DISK:-/}" "$DISK_PCT"

  # Alerts
  [[ "$ALERT_CPU" -gt 0 && "$CPU_PCT" -ge "$ALERT_CPU" ]] && \
    log_warn "HIGH CPU: ${CPU_PCT}%"
  [[ "$ALERT_MEM" -gt 0 && "$MEM_PCT" -ge "$ALERT_MEM" ]] && \
    log_warn "HIGH MEMORY: ${MEM_PCT}%"
  [[ -n "$ALERT_DISK" && "$DISK_PCT" -ge "$ALERT_DISK_PCT" ]] && \
    log_warn "HIGH DISK ${ALERT_DISK}: ${DISK_PCT}%"

  # Duration check
  if [[ "$DURATION" -gt 0 ]]; then
    ELAPSED=$(( $(date +%s) - START_TIME ))
    (( ELAPSED >= DURATION )) && break
  fi

  sleep $(( INTERVAL - 1 ))
done

echo ""
ROWS=$(wc -l < "$CSV")
log_success "Logged $ROWS samples to $CSV"
