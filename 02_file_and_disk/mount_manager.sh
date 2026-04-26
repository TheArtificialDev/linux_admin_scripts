#!/usr/bin/env bash
# =============================================================================
# mount_manager.sh — Mount/unmount filesystems; manage fstab entries
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Mount Manager"

ACTION=$(menu "Mount Manager" \
  "Show current mounts" \
  "Mount a filesystem" \
  "Unmount a filesystem" \
  "Add persistent fstab entry" \
  "Remove fstab entry" \
  "Test all fstab entries" \
  "Remount read-write / read-only")

case "$ACTION" in
  "Show current mounts")
    log_step "Mounted filesystems"
    findmnt --real -o TARGET,SOURCE,FSTYPE,OPTIONS,SIZE,AVAIL,USE% ;;

  "Mount a filesystem")
    DEVICE=$(prompt_input "Device or source (e.g. /dev/sdb1, nfs-server:/export)")
    MNT_POINT=$(prompt_input "Mount point")
    FS_TYPE=$(prompt_input "Filesystem type (ext4/xfs/nfs/cifs/auto)" "auto")
    OPTS=$(prompt_input "Mount options" "defaults")
    mkdir -p "$MNT_POINT"
    mount -t "$FS_TYPE" -o "$OPTS" "$DEVICE" "$MNT_POINT"
    log_success "Mounted $DEVICE at $MNT_POINT"
    df -h "$MNT_POINT" ;;

  "Unmount a filesystem")
    findmnt --real -o TARGET,SOURCE
    MNT_POINT=$(prompt_input "Mount point to unmount")
    if ! mountpoint -q "$MNT_POINT"; then
      log_error "$MNT_POINT is not a mount point."; exit 1
    fi
    # Check for open files
    OPEN=$(lsof "$MNT_POINT" 2>/dev/null | wc -l)
    [[ "$OPEN" -gt 1 ]] && log_warn "$OPEN open file handles on $MNT_POINT"
    umount "$MNT_POINT" && log_success "Unmounted $MNT_POINT" ;;

  "Add persistent fstab entry")
    backup_file /etc/fstab
    DEVICE=$(prompt_input "Device / UUID / LABEL (e.g. UUID=xxxx)")
    MNT_POINT=$(prompt_input "Mount point")
    FS_TYPE=$(prompt_input "Filesystem type" "ext4")
    OPTS=$(prompt_input "Options" "defaults")
    DUMP=$(prompt_input "Dump (0 or 1)" "0")
    PASS=$(prompt_input "Pass (0=no fsck, 1=root, 2=other)" "2")
    mkdir -p "$MNT_POINT"
    echo "$DEVICE  $MNT_POINT  $FS_TYPE  $OPTS  $DUMP  $PASS" >> /etc/fstab
    log_success "Entry added to /etc/fstab."
    mount "$MNT_POINT" && log_success "Mounted successfully." ;;

  "Remove fstab entry")
    backup_file /etc/fstab
    log_step "Current fstab entries:"
    nl /etc/fstab
    LINE_NO=$(prompt_input "Line number to remove")
    sed -i "${LINE_NO}d" /etc/fstab
    log_success "Line $LINE_NO removed from /etc/fstab." ;;

  "Test all fstab entries")
    log_info "Running: mount -a (dry test)"
    mount --fake -a && log_success "All fstab entries OK." || log_error "Some fstab entries failed." ;;

  "Remount read-write / read-only")
    findmnt --real -o TARGET,OPTIONS
    MNT_POINT=$(prompt_input "Mount point")
    MODE=$(menu "Mode" "Read-write (rw)" "Read-only (ro)")
    case "$MODE" in
      "Read-write (rw)") mount -o remount,rw "$MNT_POINT" && log_success "Remounted rw." ;;
      "Read-only (ro)")  mount -o remount,ro "$MNT_POINT" && log_success "Remounted ro." ;;
      exit) exit 0 ;;
    esac ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
