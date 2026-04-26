#!/usr/bin/env bash
# =============================================================================
# snapshot_manager.sh — Create/list/restore LVM or Btrfs snapshots
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Snapshot Manager"

# Detect available snapshot technology
if command -v lvcreate &>/dev/null && lvs &>/dev/null 2>&1; then
  SNAP_TYPE="lvm"
elif command -v btrfs &>/dev/null; then
  SNAP_TYPE="btrfs"
else
  log_error "No snapshot technology detected. Requires LVM or Btrfs."
  exit 1
fi

log_info "Snapshot technology: ${BOLD}$SNAP_TYPE${RESET}"

case "$SNAP_TYPE" in
  lvm)
    ACTION=$(menu "LVM Snapshot Manager" \
      "List snapshots" \
      "Create snapshot" \
      "Mount snapshot" \
      "Remove snapshot" \
      "Restore from snapshot")

    case "$ACTION" in
      "List snapshots")
        lvs -o lv_name,origin,snap_percent,lv_size,lv_path | grep -v "^$" ;;
      "Create snapshot")
        lvs
        LV_PATH=$(prompt_input "Source LV path (e.g. /dev/vg0/lv_root)")
        SNAP_NAME=$(prompt_input "Snapshot name" "snap_$(date +%Y%m%d_%H%M%S)")
        SNAP_SIZE=$(prompt_input "Snapshot size (e.g. 5G)" "5G")
        VG=$(lvs --noheadings -o vg_name "$LV_PATH" 2>/dev/null | tr -d ' ')
        lvcreate -L "$SNAP_SIZE" -s -n "$SNAP_NAME" "$LV_PATH"
        log_success "Snapshot created: /dev/$VG/$SNAP_NAME" ;;
      "Mount snapshot")
        SNAP_PATH=$(prompt_input "Snapshot LV path (e.g. /dev/vg0/snap_20240101)")
        MOUNT_POINT=$(prompt_input "Mount point" "/mnt/snapshot")
        mkdir -p "$MOUNT_POINT"
        mount -o ro "$SNAP_PATH" "$MOUNT_POINT"
        log_success "Snapshot mounted (read-only) at $MOUNT_POINT" ;;
      "Remove snapshot")
        lvs
        SNAP_PATH=$(prompt_input "Snapshot LV path")
        umount "$SNAP_PATH" 2>/dev/null || true
        lvremove -f "$SNAP_PATH"
        log_success "Snapshot removed." ;;
      "Restore from snapshot")
        log_warn "This will merge the snapshot back and is DESTRUCTIVE."
        SNAP_PATH=$(prompt_input "Snapshot LV path")
        confirm "Merge $SNAP_PATH back to origin?" "n" || exit 0
        lvconvert --merge "$SNAP_PATH"
        log_success "Snapshot merge initiated. Reboot required to complete." ;;
      exit) exit 0 ;;
    esac ;;

  btrfs)
    ACTION=$(menu "Btrfs Snapshot Manager" \
      "List subvolumes and snapshots" \
      "Create snapshot" \
      "Delete snapshot" \
      "Restore from snapshot")

    SNAP_DIR=$(prompt_input "Snapshot directory" "/.snapshots")
    mkdir -p "$SNAP_DIR"

    case "$ACTION" in
      "List subvolumes and snapshots")
        btrfs subvolume list / | sed 's/^/  /'
        echo ""
        ls -lh "$SNAP_DIR" 2>/dev/null | sed 's/^/  /' ;;
      "Create snapshot")
        SOURCE=$(prompt_input "Source subvolume path" "/")
        SNAP_NAME=$(prompt_input "Snapshot name" "snapshot_$(date +%Y%m%d_%H%M%S)")
        btrfs subvolume snapshot -r "$SOURCE" "${SNAP_DIR}/${SNAP_NAME}"
        log_success "Read-only snapshot created: ${SNAP_DIR}/${SNAP_NAME}" ;;
      "Delete snapshot")
        ls "$SNAP_DIR" | nl
        SNAP_NAME=$(prompt_input "Snapshot name to delete")
        btrfs subvolume delete "${SNAP_DIR}/${SNAP_NAME}"
        log_success "Snapshot deleted." ;;
      "Restore from snapshot")
        ls "$SNAP_DIR" | nl
        SNAP_NAME=$(prompt_input "Snapshot name to restore from")
        DEST=$(prompt_input "Restore to directory (e.g. /mnt/restore)")
        mkdir -p "$DEST"
        btrfs subvolume snapshot "${SNAP_DIR}/${SNAP_NAME}" "$DEST"
        log_success "Snapshot restored to $DEST" ;;
      exit) exit 0 ;;
    esac ;;
esac
