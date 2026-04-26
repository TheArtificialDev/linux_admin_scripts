#!/usr/bin/env bash
# =============================================================================
# uptime_monitor.sh — Check HTTP endpoints and log uptime/downtime
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

check_deps curl

log_header "Uptime Monitor"

ENDPOINTS_FILE=$(prompt_input "File with endpoints to monitor (URL per line)" "")
INTERVAL=$(prompt_input "Check interval in seconds" "60")
LOG_FILE=$(prompt_input "Log file" "/var/log/uptime_monitor.log")
SLACK_WEBHOOK=$(prompt_input "Slack webhook (leave blank to skip)" "")

# If no file, get endpoints interactively
ENDPOINTS=()
if [[ -n "$ENDPOINTS_FILE" && -f "$ENDPOINTS_FILE" ]]; then
  while IFS= read -r line; do
    [[ -n "$line" && ! "$line" =~ ^# ]] && ENDPOINTS+=("$line")
  done < "$ENDPOINTS_FILE"
else
  while true; do
    EP=$(prompt_input "Enter URL to monitor (blank to stop)" "")
    [[ -z "$EP" ]] && break
    ENDPOINTS+=("$EP")
  done
fi

[[ ${#ENDPOINTS[@]} -eq 0 ]] && { log_error "No endpoints to monitor."; exit 1; }

declare -A DOWN_SINCE
DOWN_SINCE=()

check_endpoint() {
  local url="$1"
  local http_code
  http_code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "$url" 2>/dev/null || echo "000")
  echo "$http_code"
}

log_info "Monitoring ${#ENDPOINTS[@]} endpoint(s) every ${INTERVAL}s — Ctrl+C to stop"
separator

while true; do
  TS=$(date '+%Y-%m-%d %H:%M:%S')
  echo "" >> "$LOG_FILE"
  echo "[$TS] Check cycle" >> "$LOG_FILE"

  for url in "${ENDPOINTS[@]}"; do
    CODE=$(check_endpoint "$url")
    if [[ "$CODE" =~ ^[23] ]]; then
      if [[ -n "${DOWN_SINCE[$url]:-}" ]]; then
        # Recovered
        DOWN_DUR=$(( $(date +%s) - ${DOWN_SINCE[$url]} ))
        MSG="[$TS] ✅ RECOVERED: $url (was down for ${DOWN_DUR}s)"
        echo -e "  ${GREEN}${MSG}${RESET}"
        echo "$MSG" >> "$LOG_FILE"
        [[ -n "$SLACK_WEBHOOK" ]] && curl -s -X POST "$SLACK_WEBHOOK" \
          -H 'Content-type: application/json' --data "{\"text\":\"$MSG\"}" &>/dev/null || true
        unset "DOWN_SINCE[$url]"
      else
        printf "  ${GREEN}●${RESET} %-50s ${GREEN}HTTP $CODE${RESET}\n" "$url"
        echo "[$TS] OK: $url ($CODE)" >> "$LOG_FILE"
      fi
    else
      if [[ -z "${DOWN_SINCE[$url]:-}" ]]; then
        DOWN_SINCE[$url]=$(date +%s)
        MSG="[$TS] 🚨 DOWN: $url (HTTP $CODE)"
        echo -e "  ${RED}${MSG}${RESET}"
        echo "$MSG" >> "$LOG_FILE"
        [[ -n "$SLACK_WEBHOOK" ]] && curl -s -X POST "$SLACK_WEBHOOK" \
          -H 'Content-type: application/json' --data "{\"text\":\"$MSG\"}" &>/dev/null || true
      else
        DOWN_DUR=$(( $(date +%s) - ${DOWN_SINCE[$url]} ))
        printf "  ${RED}●${RESET} %-50s ${RED}DOWN %ds${RESET}\n" "$url" "$DOWN_DUR"
      fi
    fi
  done
  sleep "$INTERVAL"
done
