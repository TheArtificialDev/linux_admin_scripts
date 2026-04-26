#!/usr/bin/env bash
# =============================================================================
# system_health_check.sh — Dashboard: CPU, memory, disk, load average
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "System Health Dashboard"

bar() {
  local pct=$1 width=40 filled=$(( pct * 40 / 100 ))
  local bar="" i
  for (( i=0; i<filled; i++ )); do bar+="█"; done
  for (( i=filled; i<width; i++ )); do bar+="░"; done
  [[ $pct -ge 90 ]] && printf "${RED}[%s] %d%%${RESET}" "$bar" "$pct" || \
  [[ $pct -ge 70 ]] && printf "${YELLOW}[%s] %d%%${RESET}" "$bar" "$pct" || \
    printf "${GREEN}[%s] %d%%${RESET}" "$bar" "$pct"
}

echo ""
echo -e "  ${BOLD}Host${RESET}    : $(hostname -f 2>/dev/null || hostname)"
echo -e "  ${BOLD}OS${RESET}      : $(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d'"' -f2 || uname -sr)"
echo -e "  ${BOLD}Kernel${RESET}  : $(uname -r)"
echo -e "  ${BOLD}Uptime${RESET}  : $(uptime -p 2>/dev/null || uptime)"
echo -e "  ${BOLD}Time${RESET}    : $(date)"
separator

# Load Average
LOAD=$(awk '{print $1, $2, $3}' /proc/loadavg)
CPUS=$(nproc)
LOAD1=$(echo "$LOAD" | awk '{print $1}')
LOAD_PCT=$(echo "scale=0; ${LOAD1%.*} * 100 / $CPUS" | bc 2>/dev/null || echo 0)
echo -e "\n  ${BOLD}CPU / Load${RESET}"
echo -e "  Load  : $(bar "${LOAD_PCT:-0}")  (1m: $LOAD)"
echo -e "  Cores : $CPUS"
CPU_PCT=$(top -bn1 2>/dev/null | grep "Cpu(s)" | awk '{print int($2+$4)}' || echo 0)
echo -e "  Usage : $(bar "$CPU_PCT")"

separator

# Memory
MEM_INFO=$(free -m | grep ^Mem)
MEM_TOTAL=$(echo "$MEM_INFO" | awk '{print $2}')
MEM_USED=$(echo "$MEM_INFO" | awk '{print $3}')
MEM_PCT=$(( MEM_USED * 100 / MEM_TOTAL ))
SWAP_INFO=$(free -m | grep ^Swap)
SWAP_TOTAL=$(echo "$SWAP_INFO" | awk '{print $2}')
SWAP_USED=$(echo "$SWAP_INFO" | awk '{print $3}')

echo -e "\n  ${BOLD}Memory${RESET}"
echo -e "  RAM   : $(bar "$MEM_PCT")  (${MEM_USED}MB / ${MEM_TOTAL}MB)"
if [[ "$SWAP_TOTAL" -gt 0 ]]; then
  SWAP_PCT=$(( SWAP_USED * 100 / SWAP_TOTAL ))
  echo -e "  Swap  : $(bar "$SWAP_PCT")  (${SWAP_USED}MB / ${SWAP_TOTAL}MB)"
fi

separator

# Disk
echo -e "\n  ${BOLD}Disk Usage${RESET}"
df -hT | tail -n +2 | grep -v "tmpfs\|devtmpfs\|loop" | while read -r fs type size used avail pct mount; do
  PCT_NUM="${pct%%%*}"
  printf "  %-20s $(bar "$PCT_NUM")  %s / %s  (%s)\n" "$mount" "$used" "$size" "$type"
done

separator

# Top processes
echo -e "\n  ${BOLD}Top 5 CPU consumers${RESET}"
ps aux --sort=-%cpu | awk 'NR>1 && NR<=6 {printf "  %-6s %-8s %5s%%  %s\n", $2, $1, $3, $11}'

echo -e "\n  ${BOLD}Top 5 Memory consumers${RESET}"
ps aux --sort=-%mem | awk 'NR>1 && NR<=6 {printf "  %-6s %-8s %5s%%  %s\n", $2, $1, $4, $11}'

separator

# Failed services
FAILED=$(systemctl list-units --failed --no-legend 2>/dev/null | wc -l)
[[ "$FAILED" -gt 0 ]] && \
  echo -e "\n  ${RED}⚠ $FAILED failed systemd unit(s)${RESET}" || \
  echo -e "\n  ${GREEN}✔ No failed systemd units${RESET}"
