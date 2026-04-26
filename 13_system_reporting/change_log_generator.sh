#!/usr/bin/env bash
# =============================================================================
# change_log_generator.sh — Generate a change log from package/file changes
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Change Log Generator"

SINCE=$(prompt_input "Generate changes since (e.g. yesterday, '2024-01-01', '7 days ago')" "yesterday")
OUTPUT="/tmp/changelog_$(hostname)_$(date +%Y%m%d_%H%M%S).txt"

{
echo "Change Log — $(date)"
echo "Host: $(hostname)"
echo "Changes since: $SINCE"
echo ""

log_step "Package changes"
detect_distro
case "$PKG_MGR" in
  apt)
    echo "=== APT Package Changes ==="
    grep -E "^(install|upgrade|remove)" /var/log/dpkg.log 2>/dev/null | \
      awk -v since="$(date -d "$SINCE" +%Y-%m-%d 2>/dev/null || date +%Y-%m-%d)" \
          '$1 >= since {print}' | tail -100 | sed 's/^/  /' ;;
  dnf|yum)
    echo "=== DNF/YUM Package Changes ==="
    grep "^Installed\|^Upgraded\|^Erased" /var/log/dnf.rpm.log 2>/dev/null | tail -50 | sed 's/^/  /' ;;
  pacman)
    grep "installed\|upgraded\|removed" /var/log/pacman.log 2>/dev/null | tail -50 | sed 's/^/  /' ;;
esac

echo ""
echo "=== File Changes (critical paths) ==="
for path in /etc/ssh /etc/passwd /etc/sudoers /etc/hosts /etc/nginx /etc/apache2 /etc/systemd; do
  [[ -d "$path" || -f "$path" ]] && \
    find "$path" -newer <(date -d "$SINCE" 2>/dev/null | xargs -I{} touch -t $(date -d "$SINCE" +%Y%m%d%H%M) /tmp/since_ref 2>/dev/null; echo /tmp/since_ref) \
      2>/dev/null | sed "s|^|  $path/|"
done 2>/dev/null

echo ""
echo "=== Systemd service changes ==="
journalctl --since "$SINCE" 2>/dev/null | grep -E "Started|Stopped|Failed|enabled|disabled" | \
  grep -i "systemctl\|service" | tail -20 | sed 's/^/  /'

echo ""
echo "=== Login events ==="
last 2>/dev/null | awk -v d="$(date -d "$SINCE" +"%a %b" 2>/dev/null)" 'NR<=20{print "  "$0}'

echo ""
echo "=== Sudo commands ==="
grep "COMMAND=" /var/log/auth.log 2>/dev/null | \
  awk -v since="$(date -d "$SINCE" +%s 2>/dev/null || date +%s)" \
      '{print}' | tail -30 | sed 's/^/  /'

} | tee "$OUTPUT"

log_success "Change log: $OUTPUT"
