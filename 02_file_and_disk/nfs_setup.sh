#!/usr/bin/env bash
# =============================================================================
# nfs_setup.sh — Configure NFS server exports or mount remote NFS shares
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "NFS Setup"

ACTION=$(menu "NFS Manager" \
  "Install NFS server" \
  "Add/show NFS export" \
  "Remove NFS export" \
  "Apply exports (exportfs)" \
  "Show current exports" \
  "Mount a remote NFS share" \
  "Add persistent NFS mount to fstab" \
  "Check NFS client mounts")

case "$ACTION" in
  "Install NFS server")
    detect_distro
    if [[ "$PKG_MGR" == "apt" ]]; then
      apt-get install -y nfs-kernel-server
    elif [[ "$PKG_MGR" =~ dnf|yum ]]; then
      $PKG_INSTALL nfs-utils
    fi
    systemctl enable --now nfs-server 2>/dev/null || systemctl enable --now nfs-kernel-server 2>/dev/null
    log_success "NFS server installed and started." ;;

  "Add/show NFS export")
    EXPORT_PATH=$(prompt_input "Directory to export (e.g. /srv/nfs/share)")
    CLIENTS=$(prompt_input "Allowed clients (e.g. 192.168.1.0/24 or *)")
    OPTS=$(prompt_input "Options" "rw,sync,no_subtree_check,no_root_squash")
    mkdir -p "$EXPORT_PATH"
    backup_file /etc/exports
    # Remove old entry if exists
    sed -i "\|^$EXPORT_PATH|d" /etc/exports
    echo "$EXPORT_PATH  $CLIENTS($OPTS)" >> /etc/exports
    log_success "Export added:"
    grep "^$EXPORT_PATH" /etc/exports
    exportfs -rav ;;

  "Remove NFS export")
    cat /etc/exports
    EXPORT_PATH=$(prompt_input "Export path to remove")
    backup_file /etc/exports
    sed -i "\|^$EXPORT_PATH|d" /etc/exports
    exportfs -rav
    log_success "Export removed: $EXPORT_PATH" ;;

  "Apply exports (exportfs)")
    exportfs -rav
    log_success "Exports reloaded." ;;

  "Show current exports")
    exportfs -v ;;

  "Mount a remote NFS share")
    SERVER=$(prompt_input "NFS server address")
    REMOTE_PATH=$(prompt_input "Remote path (e.g. /srv/share)")
    LOCAL_MNT=$(prompt_input "Local mount point")
    OPTS=$(prompt_input "Mount options" "nfsvers=4,rw,hard,timeo=600")
    mkdir -p "$LOCAL_MNT"
    mount -t nfs -o "$OPTS" "${SERVER}:${REMOTE_PATH}" "$LOCAL_MNT"
    log_success "Mounted ${SERVER}:${REMOTE_PATH} at $LOCAL_MNT"
    df -h "$LOCAL_MNT" ;;

  "Add persistent NFS mount to fstab")
    backup_file /etc/fstab
    SERVER=$(prompt_input "NFS server address")
    REMOTE_PATH=$(prompt_input "Remote path")
    LOCAL_MNT=$(prompt_input "Local mount point")
    OPTS=$(prompt_input "Options" "nfsvers=4,rw,hard,timeo=600,_netdev")
    mkdir -p "$LOCAL_MNT"
    echo "${SERVER}:${REMOTE_PATH}  $LOCAL_MNT  nfs  $OPTS  0  0" >> /etc/fstab
    log_success "Persistent NFS mount added to /etc/fstab."
    mount "$LOCAL_MNT" && log_success "Mounted." ;;

  "Check NFS client mounts")
    mount | grep nfs ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
