#!/usr/bin/env bash
# =============================================================================
# filesystem_check.sh — Run fsck on unmounted partitions with results summary
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Filesystem Check (fsck)"

log_step "Available block devices"
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT | grep -v loop

DEVICE=$(prompt_input "Device to check (e.g. /dev/sdb1)")
[[ ! -b "$DEVICE" ]] && { log_error "Block device not found: $DEVICE"; exit 1; }

# Check if mounted
if mount | grep -q "^$DEVICE "; then
  MOUNTPOINT=$(mount | grep "^$DEVICE " | awk '{print $3}')
  log_warn "Device $DEVICE is currently mounted at $MOUNTPOINT"
  log_warn "fsck should be run on unmounted filesystems."
  if confirm "Unmount $MOUNTPOINT and proceed?"; then
    umount "$MOUNTPOINT" || { log_error "Cannot unmount. Check for open files."; exit 1; }
    log_info "Unmounted $MOUNTPOINT"
    REMOUNT_AFTER=true
    REMOUNT_POINT="$MOUNTPOINT"
  else
    exit 0
  fi
fi

FSTYPE=$(blkid -s TYPE -o value "$DEVICE" 2>/dev/null || echo "unknown")
log_info "Filesystem type: $FSTYPE"

REPORT="/tmp/fsck_$(basename "$DEVICE")_$(date +%Y%m%d_%H%M%S).log"

log_step "Running fsck on $DEVICE..."
FSCK_OPTS="-y"  # auto-fix

case "$FSTYPE" in
  ext*) fsck.ext4 $FSCK_OPTS "$DEVICE" 2>&1 | tee "$REPORT" ;;
  xfs)  xfs_repair "$DEVICE" 2>&1 | tee "$REPORT" ;;
  vfat) fsck.vfat $FSCK_OPTS "$DEVICE" 2>&1 | tee "$REPORT" ;;
  btrfs)
    BTRFS_MOUNT="/tmp/btrfs_check_$$"
    mkdir -p "$BTRFS_MOUNT"
    mount "$DEVICE" "$BTRFS_MOUNT"
    btrfs scrub start -B "$BTRFS_MOUNT" 2>&1 | tee "$REPORT"
    umount "$BTRFS_MOUNT"
    rmdir "$BTRFS_MOUNT" ;;
  *) fsck -y "$DEVICE" 2>&1 | tee "$REPORT" ;;
esac

FSCK_EXIT=${PIPESTATUS[0]}

separator
if [[ "$FSCK_EXIT" -eq 0 ]]; then
  log_success "Filesystem is clean."
elif [[ "$FSCK_EXIT" -eq 1 ]]; then
  log_warn "Errors were found and corrected. Reboot recommended."
elif [[ "$FSCK_EXIT" -ge 4 ]]; then
  log_error "Uncorrected errors found. Manual intervention required."
fi

log_info "Full report saved: $REPORT"

if [[ "${REMOUNT_AFTER:-false}" == true ]]; then
  if confirm "Remount $DEVICE at $REMOUNT_POINT?"; then
    mount "$DEVICE" "$REMOUNT_POINT"
    log_success "Remounted at $REMOUNT_POINT"
  fi
fi
