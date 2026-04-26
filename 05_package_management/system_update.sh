#!/usr/bin/env bash
# =============================================================================
# system_update.sh — Full system update with pre/post snapshot support
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
detect_distro

log_header "System Update"

log_info "Distribution : ${BOLD}$DISTRO_NAME $DISTRO_VERSION${RESET}"
log_info "Package mgr  : ${BOLD}$PKG_MGR${RESET}"

# Pre-update snapshot (LVM or Btrfs)
SNAPSHOT_TAKEN=false
if confirm "Take a pre-update snapshot? (requires LVM or Btrfs)" "y"; then
  if command -v lvcreate &>/dev/null && lvs &>/dev/null 2>&1; then
    LV=$(lvs --noheadings -o lv_path 2>/dev/null | head -1 | tr -d ' ')
    VG=$(lvs --noheadings -o vg_name 2>/dev/null | head -1 | tr -d ' ')
    SNAP_NAME="snap_preupdate_$(date +%Y%m%d_%H%M%S)"
    lvcreate -L5G -s -n "$SNAP_NAME" "$LV" 2>/dev/null && \
      log_success "LVM snapshot created: /dev/$VG/$SNAP_NAME" && SNAPSHOT_TAKEN=true
  elif command -v btrfs &>/dev/null; then
    btrfs subvolume snapshot / "/.snapshots/preupdate_$(date +%Y%m%d_%H%M%S)" 2>/dev/null && \
      log_success "Btrfs snapshot created." && SNAPSHOT_TAKEN=true
  fi
  [[ "$SNAPSHOT_TAKEN" == false ]] && log_warn "No snapshot created (LVM/Btrfs not configured)."
fi

# Show pending updates
log_step "Pending updates"
case "$PKG_MGR" in
  apt)
    apt-get update -qq
    apt list --upgradable 2>/dev/null | tail -n +2 | head -30 ;;
  dnf|yum)
    $PKG_UPDATE 2>/dev/null; dnf list updates 2>/dev/null || yum list updates 2>/dev/null ;;
esac

separator

if ! confirm "Proceed with full system update?" "y"; then
  log_info "Update cancelled."; exit 0
fi

log_step "Running system update..."
START=$(date +%s)

case "$PKG_MGR" in
  apt)
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y
    DEBIAN_FRONTEND=noninteractive apt-get dist-upgrade -y
    apt-get autoremove -y
    apt-get autoclean ;;
  dnf)
    dnf upgrade -y
    dnf autoremove -y ;;
  yum)
    yum update -y
    yum autoremove -y 2>/dev/null || true ;;
  pacman)
    pacman -Syu --noconfirm ;;
esac

END=$(date +%s)
log_success "Update complete in $(( END - START )) seconds."

# Check if reboot required
REBOOT_NEEDED=false
[[ -f /var/run/reboot-required ]] && REBOOT_NEEDED=true
command -v needs-restarting &>/dev/null && needs-restarting -r 2>/dev/null || REBOOT_NEEDED=true

if [[ "$REBOOT_NEEDED" == true ]]; then
  log_warn "A system reboot is required."
  confirm "Reboot now?" "n" && reboot || log_info "Please reboot at your convenience."
fi
