#!/usr/bin/env bash
# =============================================================================
# partition_manager.sh — Interactive partition viewer and manager
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
check_deps fdisk lsblk parted

log_header "Partition Manager"

ACTION=$(menu "Partition Manager" \
  "List block devices" \
  "Show partition table for a disk" \
  "Create new partition (fdisk)" \
  "Format a partition" \
  "Label a partition" \
  "Check filesystem usage")

case "$ACTION" in
  "List block devices")
    lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,LABEL,MODEL ;;

  "Show partition table for a disk")
    lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT
    DISK=$(prompt_input "Disk device (e.g. /dev/sda)")
    [[ ! -b "$DISK" ]] && { log_error "Device not found: $DISK"; exit 1; }
    parted "$DISK" print ;;

  "Create new partition (fdisk)")
    lsblk
    DISK=$(prompt_input "Disk to partition (e.g. /dev/sdb)")
    [[ ! -b "$DISK" ]] && { log_error "Device not found: $DISK"; exit 1; }
    log_warn "This will open fdisk interactively. Type 'q' to quit without saving."
    confirm "Open fdisk on $DISK?" "n" || exit 0
    fdisk "$DISK" ;;

  "Format a partition")
    lsblk
    PART=$(prompt_input "Partition to format (e.g. /dev/sdb1)")
    [[ ! -b "$PART" ]] && { log_error "Device not found: $PART"; exit 1; }
    FS_TYPE=$(menu "Filesystem type" "ext4" "xfs" "btrfs" "vfat" "ntfs")
    [[ "$FS_TYPE" == "exit" ]] && exit 0
    log_warn "This will DESTROY all data on $PART."
    confirm "Format $PART as $FS_TYPE?" "n" || exit 0
    case "$FS_TYPE" in
      ext4)  mkfs.ext4 "$PART" ;;
      xfs)   mkfs.xfs -f "$PART" ;;
      btrfs) mkfs.btrfs -f "$PART" ;;
      vfat)  mkfs.vfat "$PART" ;;
      ntfs)  mkfs.ntfs -Q "$PART" ;;
    esac
    log_success "Formatted $PART as $FS_TYPE." ;;

  "Label a partition")
    PART=$(prompt_input "Partition (e.g. /dev/sdb1)")
    LABEL=$(prompt_input "Label")
    FS=$(blkid -s TYPE -o value "$PART" 2>/dev/null)
    case "$FS" in
      ext*) e2label "$PART" "$LABEL" ;;
      xfs)  xfs_admin -L "$LABEL" "$PART" ;;
      *)    log_error "Unsupported filesystem type: $FS"; exit 1 ;;
    esac
    log_success "Label set to '$LABEL' on $PART" ;;

  "Check filesystem usage")
    df -hT | grep -v tmpfs | grep -v devtmpfs ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
