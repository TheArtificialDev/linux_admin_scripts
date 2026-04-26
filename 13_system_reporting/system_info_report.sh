#!/usr/bin/env bash
# =============================================================================
# system_info_report.sh — Full system report: hardware, OS, network, services
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "System Information Report"

REPORT="/tmp/sysinfo_$(hostname)_$(date +%Y%m%d_%H%M%S).txt"

{
echo "============================================================"
echo " SYSTEM INFORMATION REPORT"
echo " Generated: $(date)"
echo " Host     : $(hostname -f 2>/dev/null || hostname)"
echo "============================================================"
echo ""

echo "=== OPERATING SYSTEM ==="
cat /etc/os-release 2>/dev/null | grep -E "^NAME|^VERSION=" | sed 's/^/  /'
echo "  Kernel  : $(uname -r)"
echo "  Arch    : $(uname -m)"
echo "  Uptime  : $(uptime -p 2>/dev/null || uptime)"
echo ""

echo "=== HARDWARE ==="
if command -v dmidecode &>/dev/null; then
  echo "  Manufacturer : $(dmidecode -s system-manufacturer 2>/dev/null)"
  echo "  Product      : $(dmidecode -s system-product-name 2>/dev/null)"
  echo "  Serial       : $(dmidecode -s system-serial-number 2>/dev/null)"
fi
echo "  CPU      : $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | xargs)"
echo "  CPU cores: $(nproc)"
echo "  RAM      : $(free -h | grep ^Mem | awk '{print $2}')"

echo ""
echo "=== DISK ==="
df -hT | grep -v "tmpfs\|devtmpfs\|loop" | sed 's/^/  /'

echo ""
echo "=== NETWORK INTERFACES ==="
ip -o addr show 2>/dev/null | awk '{printf "  %-12s %s\n", $2, $4}'
echo ""
echo "  Default route:"
ip route show default 2>/dev/null | sed 's/^/    /'

echo ""
echo "=== DNS ==="
cat /etc/resolv.conf | grep -v "^#" | sed 's/^/  /'

echo ""
echo "=== ACTIVE SERVICES ==="
systemctl list-units --type=service --state=running --no-legend 2>/dev/null | \
  awk '{print "  "$1}' | head -20

echo ""
echo "=== FAILED SERVICES ==="
systemctl list-units --type=service --state=failed --no-legend 2>/dev/null | \
  awk '{print "  "$1}' | head -10 || echo "  None"

echo ""
echo "=== LISTENING PORTS ==="
ss -tlnup 2>/dev/null | tail -n +2 | sed 's/^/  /'

echo ""
echo "=== DISK I/O ==="
iostat -d 2>/dev/null | head -20 | sed 's/^/  /' || echo "  (iostat not available)"

echo ""
echo "=== MEMORY DETAILS ==="
cat /proc/meminfo | grep -E "MemTotal|MemFree|MemAvailable|SwapTotal|SwapFree|Cached:|Buffers" | sed 's/^/  /'

echo ""
echo "=== TOP PROCESSES (CPU) ==="
ps aux --sort=-%cpu | head -11 | awk 'NR==1{printf "  %-8s %-6s %-6s %-6s %s\n","USER","PID","CPU%","MEM%","CMD"} NR>1{printf "  %-8s %-6s %-6s %-6s %s\n",$1,$2,$3,$4,$11}'

echo ""
echo "=== RECENT SECURITY EVENTS ==="
grep -i "failed password\|invalid user\|sudo:" /var/log/auth.log 2>/dev/null | tail -10 | sed 's/^/  /' || \
  journalctl --since "1 hour ago" -p warning --no-pager 2>/dev/null | tail -10 | sed 's/^/  /' || \
  echo "  (no auth log found)"

echo ""
echo "============================================================"
echo " END OF REPORT"
echo "============================================================"
} | tee "$REPORT"

log_success "System info report saved: $REPORT"
