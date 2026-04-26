#!/usr/bin/env bash
# =============================================================================
# oom_analyzer.sh — Parse OOM killer logs and show what was killed and why
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "OOM Killer Log Analyzer"

log_step "Checking for OOM events in dmesg..."
OOM_DMESG=$(dmesg --time-format=ctime 2>/dev/null | grep -i "oom\|killed process\|out of memory" || true)

if [[ -z "$OOM_DMESG" ]]; then
  log_info "No OOM events found in dmesg."
else
  OOM_COUNT=$(echo "$OOM_DMESG" | wc -l)
  log_warn "Found $OOM_COUNT OOM-related dmesg line(s):"
  echo "$OOM_DMESG" | while IFS= read -r line; do
    echo -e "  ${RED}●${RESET} $line"
  done
fi

separator

log_step "Checking system logs for OOM events..."
for LOGFILE in /var/log/syslog /var/log/messages /var/log/kern.log; do
  [[ -f "$LOGFILE" ]] || continue
  OOM_LOG=$(grep -i "oom\|killed process\|out of memory" "$LOGFILE" 2>/dev/null | tail -50 || true)
  if [[ -n "$OOM_LOG" ]]; then
    log_warn "OOM events in $LOGFILE:"
    echo "$OOM_LOG" | awk '{printf "  %s\n", $0}' | head -30
    break
  fi
done

separator

log_step "Current memory status"
free -h
echo ""
echo "Top memory consumers right now:"
ps aux --sort=-%mem | head -11 | awk 'NR==1{printf "\033[1m%-8s %-6s %-6s %s\033[0m\n","USER","PID","MEM%","CMD"} NR>1{printf "%-8s %-6s \033[36m%-6s\033[0m %s\n",$1,$2,$4,$11}'

separator

log_step "Memory overcommit settings"
echo "  vm.overcommit_memory = $(cat /proc/sys/vm/overcommit_memory)"
echo "  vm.overcommit_ratio  = $(cat /proc/sys/vm/overcommit_ratio)%"
echo "  vm.panic_on_oom      = $(cat /proc/sys/vm/panic_on_oom)"

separator

if confirm "Export full OOM analysis to file?"; then
  REPORT="/tmp/oom_report_$(date +%Y%m%d_%H%M%S).txt"
  {
    echo "OOM Analysis Report — $(date)"
    echo "Host: $(hostname)"
    echo ""
    echo "=== DMESG OOM EVENTS ==="
    dmesg --time-format=ctime 2>/dev/null | grep -i "oom\|killed process\|out of memory" || echo "none"
    echo ""
    echo "=== MEMORY STATUS ==="
    free -h
    echo ""
    echo "=== TOP MEMORY CONSUMERS ==="
    ps aux --sort=-%mem | head -20
  } > "$REPORT"
  log_success "Report saved: $REPORT"
fi
