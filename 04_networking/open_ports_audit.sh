#!/usr/bin/env bash
# =============================================================================
# open_ports_audit.sh — List all listening ports with process owners
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Open Ports Audit"

log_step "All listening TCP/UDP ports"
printf "  ${BOLD}%-8s %-8s %-25s %-8s %-8s %s${RESET}\n" "PROTO" "PORT" "ADDRESS" "PID" "USER" "PROCESS"
separator

if command -v ss &>/dev/null; then
  ss -tlnup 2>/dev/null | tail -n +2 | while read -r line; do
    PROTO=$(echo "$line" | awk '{print $1}')
    ADDR=$(echo "$line" | awk '{print $5}')
    PORT=$(echo "$ADDR" | rev | cut -d: -f1 | rev)
    IP=$(echo "$ADDR" | rev | cut -d: -f2- | rev)
    PID_INFO=$(echo "$line" | grep -oP 'pid=\K[0-9]+' || echo "-")
    PROC=$(ps -p "$PID_INFO" -o comm= 2>/dev/null || echo "?")
    USER=$(ps -p "$PID_INFO" -o user= 2>/dev/null || echo "?")

    if [[ "$PORT" -le 1024 ]] 2>/dev/null; then COLOR=$RED
    elif [[ "$PORT" -le 8080 ]] 2>/dev/null; then COLOR=$YELLOW
    else COLOR=$GREEN; fi

    printf "  %-8s ${COLOR}%-8s${RESET} %-25s %-8s %-8s %s\n" "$PROTO" "$PORT" "$IP" "$PID_INFO" "$USER" "$PROC"
  done
else
  netstat -tlnup 2>/dev/null | tail -n +2
fi

separator

log_step "Services listening on all interfaces (0.0.0.0 / ::)"
if command -v ss &>/dev/null; then
  ss -tlnup 2>/dev/null | grep -E '0\.0\.0\.0|::\*|LISTEN' | head -30
fi

separator

log_step "Cross-referencing with firewall rules"
if command -v firewall-cmd &>/dev/null && systemctl is-active firewalld &>/dev/null; then
  log_info "Firewalld allowed ports:"
  firewall-cmd --list-ports 2>/dev/null | tr ' ' '\n' | sed 's/^/  /'
elif command -v iptables &>/dev/null; then
  log_info "iptables ACCEPT rules:"
  iptables -L INPUT -n | grep ACCEPT | sed 's/^/  /'
fi

separator
REPORT="/tmp/ports_audit_$(date +%Y%m%d_%H%M%S).txt"
if confirm "Save report to file?"; then
  ss -tlnup > "$REPORT" 2>/dev/null || netstat -tlnup > "$REPORT" 2>/dev/null
  log_success "Saved: $REPORT"
fi
