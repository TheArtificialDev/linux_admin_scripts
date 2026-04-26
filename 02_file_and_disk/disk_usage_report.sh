#!/usr/bin/env bash
# =============================================================================
# disk_usage_report.sh — Colorized disk usage by mount point and top consumers
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Disk Usage Report"

WARN_PCT=80
CRIT_PCT=90
TOP_N=$(prompt_input "Show top N directories by size" "15")
SCAN_PATH=$(prompt_input "Directory to scan for top consumers" "/")

log_step "Filesystem usage"
printf "%-20s %8s %8s %8s %5s %s\n" "Filesystem" "Size" "Used" "Avail" "Use%" "Mounted on"
separator

while read -r fs size used avail pct mount; do
  pct_num="${pct%%%*}"
  if   (( pct_num >= CRIT_PCT )); then COLOR=$RED
  elif (( pct_num >= WARN_PCT )); then COLOR=$YELLOW
  else                                  COLOR=$GREEN
  fi
  printf "%-20s %8s %8s %8s ${COLOR}%5s${RESET} %s\n" "$fs" "$size" "$used" "$avail" "$pct" "$mount"
done < <(df -hT | tail -n +2 | grep -v tmpfs | grep -v devtmpfs)

separator

log_step "Top $TOP_N directories in $SCAN_PATH"
spinner_start "Scanning..."
du -hx "$SCAN_PATH" --max-depth=4 2>/dev/null | sort -rh | head -n "$TOP_N"
spinner_stop

separator

log_step "Inode usage"
df -i | tail -n +2 | awk '{
  pct=$5; gsub(/%/,"",pct)
  if (pct+0 >= 90) color="\033[0;31m"
  else if (pct+0 >= 80) color="\033[1;33m"
  else color="\033[0;32m"
  printf "%-25s %12s %10s " color" %s\033[0m  %s\n", $1, $2, $3, $5, $6
}'

log_success "Report complete."
