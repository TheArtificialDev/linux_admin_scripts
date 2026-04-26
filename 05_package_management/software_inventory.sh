#!/usr/bin/env bash
# =============================================================================
# software_inventory.sh — Generate a full installed software inventory to CSV
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

detect_distro

log_header "Software Inventory"

OUTPUT_DIR=$(prompt_input "Output directory" "/tmp")
HOSTNAME_CLEAN=$(hostname | tr '.' '_')
CSV="$OUTPUT_DIR/software_inventory_${HOSTNAME_CLEAN}_$(date +%Y%m%d).csv"
JSON="$OUTPUT_DIR/software_inventory_${HOSTNAME_CLEAN}_$(date +%Y%m%d).json"

log_step "Generating software inventory..."
spinner_start "Scanning..."

echo "name,version,architecture,install_date,size" > "$CSV"

case "$PKG_MGR" in
  apt)
    dpkg-query -W -f='${Package},${Version},${Architecture},${Installed-Size}\n' 2>/dev/null | \
      while IFS=',' read -r name ver arch size; do
        idate=$(stat -c '%y' "/var/lib/dpkg/info/${name}.list" 2>/dev/null | cut -d' ' -f1 || echo "unknown")
        echo "$name,$ver,$arch,$idate,${size}KB"
      done >> "$CSV" ;;
  dnf|yum)
    rpm -qa --qf "%{NAME},%{VERSION}-%{RELEASE},%{ARCH},%{INSTALLTIME:date},%{SIZE}\n" >> "$CSV" ;;
  pacman)
    pacman -Q | while read -r name ver; do
      arch=$(pacman -Qi "$name" 2>/dev/null | grep Architecture | awk '{print $3}')
      echo "$name,$ver,$arch,,0"
    done >> "$CSV" ;;
esac

spinner_stop
TOTAL=$(wc -l < "$CSV")
log_success "CSV inventory: $CSV (${TOTAL} packages)"

# Also generate JSON
python3 - <<PYEOF 2>/dev/null || true
import csv, json
with open("$CSV") as f:
    rows = list(csv.DictReader(f))
with open("$JSON", "w") as f:
    json.dump({"host": "$(hostname)", "generated": "$(date -Iseconds)", "packages": rows}, f, indent=2)
PYEOF

[[ -f "$JSON" ]] && log_success "JSON inventory: $JSON"

# Summary stats
log_step "Summary"
echo -e "  Total packages  : $(( TOTAL - 1 ))"
echo -e "  Host            : $(hostname)"
echo -e "  OS              : $DISTRO_NAME $DISTRO_VERSION"
echo -e "  Kernel          : $(uname -r)"
echo -e "  Generated       : $(date)"
