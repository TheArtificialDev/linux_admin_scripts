#!/usr/bin/env bash
# =============================================================================
# lvm_manager.sh — Manage LVM physical volumes, volume groups, and logical volumes
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
check_deps pvcreate vgcreate lvcreate pvs vgs lvs

log_header "LVM Manager"

ACTION=$(menu "LVM Manager" \
  "Show LVM overview" \
  "Create physical volume (PV)" \
  "Create volume group (VG)" \
  "Create logical volume (LV)" \
  "Extend logical volume" \
  "Remove logical volume" \
  "Resize filesystem after LV extend")

case "$ACTION" in
  "Show LVM overview")
    log_step "Physical Volumes"; pvs
    log_step "Volume Groups";    vgs
    log_step "Logical Volumes";  lvs -o +devices ;;

  "Create physical volume (PV)")
    lsblk
    DEVICE=$(prompt_input "Block device to initialize as PV (e.g. /dev/sdb)")
    [[ ! -b "$DEVICE" ]] && { log_error "Device not found."; exit 1; }
    log_warn "This will destroy all data on $DEVICE."
    confirm "Initialize $DEVICE as PV?" "n" || exit 0
    pvcreate "$DEVICE"
    log_success "PV created: $DEVICE"; pvs ;;

  "Create volume group (VG)")
    pvs
    VG_NAME=$(prompt_input "Volume group name")
    PV_LIST=$(prompt_input "PVs to include (space-separated, e.g. /dev/sdb /dev/sdc)")
    vgcreate "$VG_NAME" $PV_LIST
    log_success "VG '$VG_NAME' created."; vgs ;;

  "Create logical volume (LV)")
    vgs
    VG_NAME=$(prompt_input "Volume group name")
    LV_NAME=$(prompt_input "Logical volume name")
    SIZE=$(prompt_input "Size (e.g. 10G, 50%FREE)")
    FS_TYPE=$(menu "Filesystem to create" "ext4" "xfs" "none")

    if [[ "$SIZE" == *"FREE"* ]]; then
      lvcreate -l "$SIZE" -n "$LV_NAME" "$VG_NAME"
    else
      lvcreate -L "$SIZE" -n "$LV_NAME" "$VG_NAME"
    fi

    LV_PATH="/dev/$VG_NAME/$LV_NAME"
    log_success "LV created: $LV_PATH"

    if [[ "$FS_TYPE" != "none" && "$FS_TYPE" != "exit" ]]; then
      case "$FS_TYPE" in
        ext4) mkfs.ext4 "$LV_PATH" ;;
        xfs)  mkfs.xfs "$LV_PATH" ;;
      esac
      log_success "Filesystem $FS_TYPE created on $LV_PATH"
      MNT=$(prompt_input "Mount point (leave blank to skip)" "")
      if [[ -n "$MNT" ]]; then
        mkdir -p "$MNT"
        mount "$LV_PATH" "$MNT"
        echo "$LV_PATH $MNT $FS_TYPE defaults 0 2" >> /etc/fstab
        log_success "Mounted at $MNT and added to fstab."
      fi
    fi ;;

  "Extend logical volume")
    lvs
    LV_PATH=$(prompt_input "LV path (e.g. /dev/vg0/lv_data)")
    EXTEND_BY=$(prompt_input "Extend by (e.g. +5G or +100%FREE)")
    lvextend -L "$EXTEND_BY" "$LV_PATH" || lvextend -l "$EXTEND_BY" "$LV_PATH"
    log_success "LV extended. Run 'Resize filesystem' to grow the FS." ;;

  "Remove logical volume")
    lvs
    LV_PATH=$(prompt_input "LV path to remove (e.g. /dev/vg0/lv_old)")
    log_warn "This will DESTROY all data on $LV_PATH."
    confirm "Remove $LV_PATH?" "n" || exit 0
    umount "$LV_PATH" 2>/dev/null || true
    lvremove -f "$LV_PATH"
    log_success "LV removed: $LV_PATH" ;;

  "Resize filesystem after LV extend")
    LV_PATH=$(prompt_input "LV path (e.g. /dev/vg0/lv_data)")
    FS_TYPE=$(blkid -s TYPE -o value "$LV_PATH" 2>/dev/null)
    case "$FS_TYPE" in
      ext*)  resize2fs "$LV_PATH" && log_success "ext filesystem resized." ;;
      xfs)   MNT=$(findmnt -n -o TARGET "$LV_PATH" 2>/dev/null || prompt_input "Mount point")
             xfs_growfs "$MNT" && log_success "XFS filesystem grown." ;;
      *)     log_error "Unsupported FS: $FS_TYPE. Resize manually." ;;
    esac ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
