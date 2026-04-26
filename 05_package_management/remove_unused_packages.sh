#!/usr/bin/env bash
# =============================================================================
# remove_unused_packages.sh — Find and remove orphaned/unused packages
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
detect_distro

log_header "Remove Unused Packages"

log_step "Scanning for unused/orphaned packages..."

case "$PKG_MGR" in
  apt)
    apt-get update -qq
    ORPHANS=$(deborphan 2>/dev/null || apt-mark showauto 2>/dev/null | head -20)
    AUTOREMOVE_LIST=$(apt-get --dry-run autoremove 2>/dev/null | grep "^Remv" | awk '{print $2}')
    echo -e "\n${BOLD}Packages marked for autoremove:${RESET}"
    echo "$AUTOREMOVE_LIST" | sed 's/^/  /' | head -40
    ORPHAN_COUNT=$(echo "$AUTOREMOVE_LIST" | grep -c . || true)
    log_info "$ORPHAN_COUNT package(s) can be autoremoved."
    if [[ "$ORPHAN_COUNT" -gt 0 ]]; then
      confirm "Run apt autoremove?" "y" && apt-get autoremove -y && log_success "Autoremove complete."
    fi
    log_step "Old config files (rc state)"
    dpkg -l | awk '/^rc/ {print $2}' | head -20 | sed 's/^/  /'
    PURGE_LIST=$(dpkg -l | awk '/^rc/ {print $2}')
    if [[ -n "$PURGE_LIST" ]]; then
      confirm "Purge old config files?" "y" && echo "$PURGE_LIST" | xargs dpkg --purge 2>/dev/null && log_success "Config files purged."
    fi ;;

  dnf|yum)
    log_step "Orphaned packages"
    if command -v dnf &>/dev/null; then
      ORPHANS=$(dnf repoquery --extras --installed 2>/dev/null | head -30)
      echo "$ORPHANS" | sed 's/^/  /'
      confirm "Remove orphaned packages?" "n" && dnf remove $(echo "$ORPHANS") -y
    else
      package-cleanup --leaves 2>/dev/null | head -20 | sed 's/^/  /'
    fi ;;

  pacman)
    log_step "Orphaned packages"
    ORPHANS=$(pacman -Qdt 2>/dev/null)
    if [[ -z "$ORPHANS" ]]; then
      log_success "No orphans found."
    else
      echo "$ORPHANS" | sed 's/^/  /'
      confirm "Remove orphaned packages?" "y" && pacman -Rns $(pacman -Qdtq) --noconfirm
    fi ;;
esac

log_step "Package cache size"
case "$PKG_MGR" in
  apt)    du -sh /var/cache/apt/archives/ 2>/dev/null ;;
  dnf|yum) du -sh /var/cache/dnf/ 2>/dev/null ;;
esac

if confirm "Clean package cache?"; then
  case "$PKG_MGR" in
    apt)    apt-get clean && log_success "APT cache cleaned." ;;
    dnf)    dnf clean all && log_success "DNF cache cleaned." ;;
    yum)    yum clean all && log_success "YUM cache cleaned." ;;
    pacman) pacman -Sc --noconfirm && log_success "Pacman cache cleaned." ;;
  esac
fi
