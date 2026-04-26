#!/usr/bin/env bash
# =============================================================================
# user_quota_manager.sh — Manage disk quotas per user or group
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
check_deps quota quotacheck edquota repquota

log_header "User Quota Manager"

QUOTA_FS=$(awk '$4 ~ /usrquota|grpquota/ {print $1, $2}' /etc/fstab 2>/dev/null || true)
if [[ -z "$QUOTA_FS" ]]; then
  log_warn "No filesystems with quota enabled found in /etc/fstab."
  log_info "Add 'usrquota,grpquota' to mount options in /etc/fstab and remount."
  exit 1
fi

log_info "Quota-enabled filesystems:"; echo "$QUOTA_FS" | sed 's/^/  /'
FS=$(prompt_input "Filesystem to manage" "/home")

ACTION=$(menu "Quota Manager" \
  "Show all quotas" "Set user quota" "Set group quota" \
  "Clear user quota" "Initialize quota database")

case "$ACTION" in
  "Show all quotas") repquota -as "$FS" ;;
  "Set user quota")
    USERNAME=$(prompt_input "Username")
    id "$USERNAME" &>/dev/null || { log_error "User not found."; exit 1; }
    SOFT=$(prompt_input "Soft limit" "900M"); HARD=$(prompt_input "Hard limit" "1G")
    setquota -u "$USERNAME" "$SOFT" "$HARD" 0 0 "$FS"
    log_success "Quota set for $USERNAME on $FS"
    quota -vs "$USERNAME" ;;
  "Set group quota")
    GNAME=$(prompt_input "Group name")
    getent group "$GNAME" &>/dev/null || { log_error "Group not found."; exit 1; }
    SOFT=$(prompt_input "Soft limit" "4G"); HARD=$(prompt_input "Hard limit" "5G")
    setquota -g "$GNAME" "$SOFT" "$HARD" 0 0 "$FS"
    log_success "Quota set for group $GNAME on $FS" ;;
  "Clear user quota")
    USERNAME=$(prompt_input "Username")
    setquota -u "$USERNAME" 0 0 0 0 "$FS"
    log_success "Quota cleared for $USERNAME (unlimited)." ;;
  "Initialize quota database")
    spinner_start "Scanning filesystem..."
    quotacheck -ugmf "$FS" 2>&1 && spinner_stop && log_success "Quota database initialized."
    quotaon -v "$FS" ;;
  exit) log_info "Aborted."; exit 0 ;;
esac
