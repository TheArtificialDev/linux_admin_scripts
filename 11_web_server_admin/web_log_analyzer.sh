#!/usr/bin/env bash
# =============================================================================
# web_log_analyzer.sh — Parse Nginx/Apache access logs for statistics
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Web Access Log Analyzer"

LOG_FILE=$(prompt_input "Access log path" "/var/log/nginx/access.log")
[[ ! -f "$LOG_FILE" ]] && { log_error "File not found: $LOG_FILE"; exit 1; }

REPORT="/tmp/web_log_report_$(date +%Y%m%d_%H%M%S).txt"
TOTAL=$(wc -l < "$LOG_FILE")
log_info "Analyzing: $LOG_FILE ($TOTAL lines)"

{
echo "Web Access Log Analysis — $(date)"
echo "Log: $LOG_FILE"
echo "Total lines: $TOTAL"
echo ""

log_step "Top 10 requested URLs"
awk '{print $7}' "$LOG_FILE" | sort | uniq -c | sort -rn | head -10 | \
  awk '{printf "  %6d  %s\n", $1, $2}'

separator

log_step "Top 10 client IPs"
awk '{print $1}' "$LOG_FILE" | sort | uniq -c | sort -rn | head -10 | \
  awk '{printf "  %6d  %s\n", $1, $2}'

separator

log_step "HTTP status code distribution"
awk '{print $9}' "$LOG_FILE" | grep -E '^[0-9]{3}$' | sort | uniq -c | sort -rn | \
  while read -r count code; do
    case "$code" in
      2*) COLOR=$GREEN ;;
      3*) COLOR=$CYAN ;;
      4*) COLOR=$YELLOW ;;
      5*) COLOR=$RED ;;
      *)  COLOR=$RESET ;;
    esac
    printf "  ${COLOR}%-5s${RESET}  %6d requests\n" "$code" "$count"
  done

separator

log_step "Top 10 user agents"
awk -F'"' '{print $6}' "$LOG_FILE" | sort | uniq -c | sort -rn | head -10 | \
  awk '{printf "  %6d  %s\n", $1, substr($0, index($0,$2))}' | cut -c1-100

separator

log_step "Requests by hour of day"
awk '{print $4}' "$LOG_FILE" | cut -d: -f2 | sort | uniq -c | \
  awk '{printf "  %02dh  %6d  ", $2, $1; for(i=0;i<$1/100;i++) printf "█"; printf "\n"}' | sort -k1

separator

log_step "Potential scan/attack patterns"
SUSPICIOUS=$(grep -iE "(\.php\?.*=|\.asp|select.*from|union.*select|' or '|<script|/etc/passwd|../|cmd=|exec\()" "$LOG_FILE" 2>/dev/null | wc -l)
echo -e "  Suspicious requests: ${SUSPICIOUS}"
if [[ "$SUSPICIOUS" -gt 0 ]]; then
  grep -iE "(union.*select|<script|/etc/passwd|cmd=)" "$LOG_FILE" 2>/dev/null | \
    awk '{print $1, $7}' | head -10 | sed 's/^/  /'
fi

} | tee "$REPORT"

log_success "Report saved: $REPORT"
