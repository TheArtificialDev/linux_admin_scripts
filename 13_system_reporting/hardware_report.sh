#!/usr/bin/env bash
# =============================================================================
# hardware_report.sh — CPU, memory, BIOS, PCI, USB, storage hardware summary
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Hardware Report"

REPORT="/tmp/hardware_$(hostname)_$(date +%Y%m%d_%H%M%S).txt"

{
echo "Hardware Report — $(date)"
echo "Host: $(hostname)"
echo ""

echo "=== CPU ==="
lscpu 2>/dev/null | grep -E "Architecture|CPU\(s\)|Thread|Core|Socket|Model name|MHz|Cache" | sed 's/^/  /'

echo ""
echo "=== MEMORY ==="
dmidecode -t memory 2>/dev/null | grep -E "Size:|Type:|Speed:|Manufacturer:|Part Number:" | grep -v "No Module\|Unknown" | sed 's/^/  /'
free -h | sed 's/^/  /'

echo ""
echo "=== STORAGE DEVICES ==="
lsblk -o NAME,SIZE,TYPE,MODEL,TRAN,MOUNTPOINT 2>/dev/null | sed 's/^/  /'
echo ""
fdisk -l 2>/dev/null | grep "^Disk /dev" | sed 's/^/  /'

echo ""
echo "=== SMART DISK HEALTH ==="
if command -v smartctl &>/dev/null; then
  for disk in $(lsblk -nd -o NAME,TYPE | grep disk | awk '{print $1}'); do
    HEALTH=$(smartctl -H "/dev/$disk" 2>/dev/null | grep "SMART overall" | awk '{print $NF}')
    printf "  /dev/%-10s  SMART: %s\n" "$disk" "${HEALTH:-N/A}"
  done
fi

echo ""
echo "=== PCI DEVICES ==="
lspci 2>/dev/null | sed 's/^/  /' | head -30

echo ""
echo "=== USB DEVICES ==="
lsusb 2>/dev/null | sed 's/^/  /'

echo ""
echo "=== NETWORK ADAPTERS ==="
lspci 2>/dev/null | grep -i "ethernet\|wireless\|network" | sed 's/^/  /'

echo ""
echo "=== BIOS / FIRMWARE ==="
dmidecode -t bios 2>/dev/null | grep -E "Vendor:|Version:|Release Date:" | sed 's/^/  /'

echo ""
echo "=== GPU ==="
lspci 2>/dev/null | grep -i "vga\|3d\|display" | sed 's/^/  /'

echo ""
echo "=== TEMPERATURE SENSORS ==="
if command -v sensors &>/dev/null; then
  sensors 2>/dev/null | sed 's/^/  /'
else
  echo "  (install 'lm-sensors' and run 'sensors-detect' for temperature monitoring)"
fi

} | tee "$REPORT"

log_success "Hardware report: $REPORT"
