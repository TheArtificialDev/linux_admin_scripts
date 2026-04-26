#!/usr/bin/env bash
# =============================================================================
# boot_time_analyzer.sh — Boot time analysis with slow units highlighted
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Boot Time Analyzer"

log_step "Overall boot time summary"
systemd-analyze 2>/dev/null || { log_error "systemd-analyze not available."; exit 1; }

separator

SLOW_THRESHOLD=$(prompt_input "Highlight units slower than (seconds)" "5")

log_step "Blame list (slowest units first)"
systemd-analyze blame 2>/dev/null | while read -r time unit; do
  # Parse time (could be 5.123s, 1min 2.3s, etc.)
  SECS=$(echo "$time" | awk '{
    t = $0
    secs = 0
    if (match(t, /([0-9]+)min/, a)) secs += a[1] * 60
    if (match(t, /([0-9.]+)s/, a)) secs += a[1]
    if (match(t, /([0-9.]+)ms/, a)) secs += a[1] / 1000
    printf "%.1f", secs
  }')

  if awk "BEGIN { exit !($SECS >= $SLOW_THRESHOLD) }"; then
    printf "  ${RED}%-20s  %s${RESET}\n" "$time" "$unit"
  else
    printf "  ${GREEN}%-20s  ${DIM}%s${RESET}\n" "$time" "$unit"
  fi
done | head -30

separator

log_step "Critical-path chain"
systemd-analyze critical-chain 2>/dev/null | head -30

separator

log_step "Boot plot (SVG)"
if confirm "Generate boot timing plot (SVG)?"; then
  SVG="/tmp/boot_plot_$(date +%Y%m%d_%H%M%S).svg"
  systemd-analyze plot > "$SVG" 2>/dev/null
  log_success "Plot saved: $SVG (open with a browser)"
fi

log_step "Service startup recommendations"
# Find services over threshold
SLOW_SERVICES=$(systemd-analyze blame 2>/dev/null | awk '{
    t = $1; unit = $2
    secs = 0
    if (match(t, /([0-9]+)min/, a)) secs += a[1] * 60
    if (match(t, /([0-9.]+)s/, a)) secs += a[1]
    if (secs >= '"$SLOW_THRESHOLD"') print unit
}' | head -5)

if [[ -n "$SLOW_SERVICES" ]]; then
  log_warn "Consider reviewing these slow-starting services:"
  echo "$SLOW_SERVICES" | while read -r svc; do
    echo -e "  ${YELLOW}→${RESET} $svc"
    echo -e "    ${DIM}Tip: Consider enabling socket activation or delaying this service.${RESET}"
  done
fi
