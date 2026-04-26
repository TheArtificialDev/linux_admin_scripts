#!/usr/bin/env bash
# =============================================================================
# package_audit.sh — List installed packages, versions, and pending updates
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

detect_distro

log_header "Package Audit"

log_info "Distribution: $DISTRO_NAME  Package manager: $PKG_MGR"

ACTION=$(menu "Package Audit" \
  "Show installed package count" \
  "List all installed packages" \
  "Search installed package" \
  "Show pending updates" \
  "Show recently installed packages" \
  "Show recently removed packages" \
  "Find duplicate shared libraries" \
  "Export full package list to CSV")

case "$ACTION" in
  "Show installed package count")
    case "$PKG_MGR" in
      apt)    TOTAL=$(dpkg -l | grep "^ii" | wc -l) ;;
      dnf|yum) TOTAL=$(rpm -qa | wc -l) ;;
      pacman) TOTAL=$(pacman -Q | wc -l) ;;
      *)      TOTAL="unknown" ;;
    esac
    log_success "Total installed packages: $TOTAL" ;;

  "List all installed packages")
    case "$PKG_MGR" in
      apt)    dpkg -l | grep "^ii" | awk '{printf "%-40s %s\n", $2, $3}' | less ;;
      dnf|yum) rpm -qa --qf "%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n" | sort | less ;;
      pacman) pacman -Q | less ;;
    esac ;;

  "Search installed package")
    QUERY=$(prompt_input "Package name or pattern")
    case "$PKG_MGR" in
      apt)    dpkg -l "*${QUERY}*" 2>/dev/null | grep "^ii" | awk '{print $2, $3}' ;;
      dnf|yum) rpm -qa "*${QUERY}*" ;;
      pacman) pacman -Q | grep "$QUERY" ;;
    esac ;;

  "Show pending updates")
    log_step "Checking for updates..."
    spinner_start "Refreshing..."
    case "$PKG_MGR" in
      apt)
        apt-get update -qq 2>/dev/null
        spinner_stop
        apt list --upgradable 2>/dev/null | tail -n +2 ;;
      dnf)  spinner_stop; dnf list updates 2>/dev/null ;;
      yum)  spinner_stop; yum list updates 2>/dev/null ;;
    esac ;;

  "Show recently installed packages")
    DAYS=$(prompt_input "Within last N days" "7")
    case "$PKG_MGR" in
      apt)    grep -i "^install\|upgrade" /var/log/dpkg.log* 2>/dev/null | \
                awk -v d="$(date -d "-$DAYS days" +%Y-%m-%d)" '$1 >= d' | tail -50 ;;
      dnf|yum) rpm -qa --last | head -30 ;;
    esac ;;

  "Show recently removed packages")
    case "$PKG_MGR" in
      apt)  grep "^remove" /var/log/dpkg.log 2>/dev/null | tail -30 ;;
      dnf|yum) grep -i "^Erased" /var/log/dnf.rpm.log 2>/dev/null | tail -30 ;;
    esac ;;

  "Find duplicate shared libraries")
    log_step "Checking for duplicate .so files..."
    find /usr/lib /usr/lib64 /lib -name "*.so.*" 2>/dev/null | \
      xargs -I{} basename {} | sort | uniq -d | head -20 | sed 's/^/  /' ;;

  "Export full package list to CSV")
    CSV="/tmp/packages_$(hostname)_$(date +%Y%m%d).csv"
    echo "name,version,arch" > "$CSV"
    case "$PKG_MGR" in
      apt)    dpkg-query -W -f='${Package},${Version},${Architecture}\n' >> "$CSV" ;;
      dnf|yum) rpm -qa --qf "%{NAME},%{VERSION},%{ARCH}\n" >> "$CSV" ;;
    esac
    log_success "Package list exported: $CSV ($(wc -l < "$CSV") packages)" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
