#!/usr/bin/env bash
# =============================================================================
# alert_on_threshold.sh — Email/Slack alerts when CPU/RAM/disk thresholds exceeded
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Threshold Alert Monitor"

CPU_THRESHOLD=$(prompt_input "CPU alert threshold %" "90")
MEM_THRESHOLD=$(prompt_input "Memory alert threshold %" "90")
DISK_THRESHOLD=$(prompt_input "Disk usage alert threshold %" "85")
DISK_MOUNT=$(prompt_input "Disk mount to watch" "/")
CHECK_INTERVAL=$(prompt_input "Check every N seconds" "60")
ALERT_EMAIL=$(prompt_input "Alert email (leave blank to skip)" "")
SLACK_WEBHOOK=$(prompt_input "Slack webhook URL (leave blank to skip)" "")
COOLDOWN=$(prompt_input "Alert cooldown (seconds, prevent repeat alerts)" "300")

declare -A LAST_ALERT_TIME
LAST_ALERT_TIME=([cpu]=0 [mem]=0 [disk]=0)

send_alert() {
  local type="$1" msg="$2"
  local NOW=$(date +%s)
  local LAST=${LAST_ALERT_TIME[$type]:-0}

  if (( NOW - LAST < COOLDOWN )); then
    log_info "Alert '$type' suppressed (cooldown: $((COOLDOWN - NOW + LAST))s remaining)"
    return
  fi

  LAST_ALERT_TIME[$type]=$NOW
  local SUBJECT="[ALERT] $type on $(hostname)"
  log_warn "$msg"

  [[ -n "$ALERT_EMAIL" ]] && command -v mail &>/dev/null && \
    echo "$msg" | mail -s "$SUBJECT" "$ALERT_EMAIL" 2>/dev/null || true

  [[ -n "$SLACK_WEBHOOK" ]] && curl -s -X POST "$SLACK_WEBHOOK" \
    -H 'Content-type: application/json' \
    --data "{\"text\":\"🚨 *$SUBJECT*\n$msg\"}" &>/dev/null || true
}

log_info "Monitoring: CPU>${CPU_THRESHOLD}%  MEM>${MEM_THRESHOLD}%  DISK(${DISK_MOUNT})>${DISK_THRESHOLD}%"
log_info "Interval: ${CHECK_INTERVAL}s | Cooldown: ${COOLDOWN}s | Press Ctrl+C to stop"
separator

while true; do
  TS=$(date '+%Y-%m-%d %H:%M:%S')

  # CPU
  CPU_IDLE=$(vmstat 1 2 2>/dev/null | tail -1 | awk '{print $15}' || echo 0)
  CPU_PCT=$(( 100 - CPU_IDLE ))
  (( CPU_PCT >= CPU_THRESHOLD )) && \
    send_alert "cpu" "[$TS] HIGH CPU on $(hostname): ${CPU_PCT}% (threshold: ${CPU_THRESHOLD}%)"

  # Memory
  MEM_TOTAL=$(grep MemTotal /proc/meminfo | awk '{print $2}')
  MEM_AVAIL=$(grep MemAvailable /proc/meminfo | awk '{print $2}')
  MEM_USED=$(( MEM_TOTAL - MEM_AVAIL ))
  MEM_PCT=$(( MEM_USED * 100 / MEM_TOTAL ))
  (( MEM_PCT >= MEM_THRESHOLD )) && \
    send_alert "mem" "[$TS] HIGH MEMORY on $(hostname): ${MEM_PCT}% (${MEM_USED}KB / ${MEM_TOTAL}KB)"

  # Disk
  DISK_PCT=$(df "$DISK_MOUNT" 2>/dev/null | tail -1 | awk '{gsub(/%/,""); print $5}')
  (( DISK_PCT >= DISK_THRESHOLD )) && \
    send_alert "disk" "[$TS] HIGH DISK ${DISK_MOUNT} on $(hostname): ${DISK_PCT}% (threshold: ${DISK_THRESHOLD}%)"

  printf "\r[%s] CPU: %3d%%  MEM: %3d%%  DISK(%s): %3d%%" \
    "$TS" "$CPU_PCT" "$MEM_PCT" "$DISK_MOUNT" "$DISK_PCT"

  sleep "$CHECK_INTERVAL"
done
