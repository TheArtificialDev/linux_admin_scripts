#!/usr/bin/env bash
# =============================================================================
# failed_services_report.sh — Show all failed units with journal excerpts
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Failed Services Report"

log_step "Failed systemd units"
FAILED_UNITS=$(systemctl list-units --failed --no-legend 2>/dev/null)

if [[ -z "$FAILED_UNITS" ]]; then
  log_success "No failed systemd units found."
else
  echo -e "\n${BOLD}Failed Units:${RESET}"
  echo "$FAILED_UNITS" | while read -r unit load active sub desc; do
    echo -e "\n  ${RED}✗${RESET} ${BOLD}$unit${RESET}"
    echo -e "    ${DIM}Load: $load  Active: $active  Sub: $sub${RESET}"
    echo -e "    Recent logs:"
    journalctl -u "$unit" -n 10 --no-pager 2>/dev/null | tail -10 | sed 's/^/    /'
    echo ""
  done
fi

separator

log_step "Units in failed state for long time"
systemctl list-units --state=failed --no-legend 2>/dev/null | \
  awk '{print $1}' | while read -r unit; do
    SINCE=$(systemctl show "$unit" -p ActiveEnterTimestamp 2>/dev/null | cut -d= -f2)
    echo -e "  ${RED}$unit${RESET}  since: ${DIM}$SINCE${RESET}"
  done

separator

log_step "Units that failed during boot"
journalctl -b --no-pager -p err..emerg 2>/dev/null | grep -i "failed\|error" | head -30 | \
  sed 's/^/  /'

separator

REPORT="/tmp/failed_services_$(date +%Y%m%d_%H%M%S).txt"
if confirm "Save full report to file?"; then
  {
    echo "Failed Services Report — $(date)"
    echo "Host: $(hostname)"
    echo ""
    systemctl list-units --failed
    echo ""
    echo "=== Boot errors ==="
    journalctl -b -p err..emerg --no-pager
  } > "$REPORT"
  log_success "Report saved: $REPORT"
fi

if confirm "Reset all failed units?"; then
  systemctl reset-failed
  log_success "All failed units reset."
fi
