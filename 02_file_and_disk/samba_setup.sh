#!/usr/bin/env bash
# =============================================================================
# samba_setup.sh — Set up and manage Samba shares with user authentication
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
CONF="/etc/samba/smb.conf"

log_header "Samba Share Manager"

ACTION=$(menu "Samba Manager" \
  "Install Samba" \
  "Add share" \
  "List shares" \
  "Add Samba user" \
  "Remove Samba user" \
  "Restart Samba services" \
  "Test Samba configuration" \
  "Show active connections")

case "$ACTION" in
  "Install Samba")
    detect_distro
    [[ "$PKG_MGR" == "apt" ]] && apt-get install -y samba || $PKG_INSTALL samba
    systemctl enable --now smbd nmbd 2>/dev/null || systemctl enable --now smb nmb 2>/dev/null
    log_success "Samba installed and started." ;;

  "Add share")
    [[ ! -f "$CONF" ]] && { log_error "smb.conf not found. Install Samba first."; exit 1; }
    backup_file "$CONF"
    SHARE_NAME=$(prompt_input "Share name")
    SHARE_PATH=$(prompt_input "Directory to share")
    COMMENT=$(prompt_input "Comment" "Samba Share")
    BROWSEABLE=$(prompt_input "Browseable? [yes/no]" "yes")
    WRITABLE=$(prompt_input "Writable? [yes/no]" "yes")
    VALID_USERS=$(prompt_input "Valid users (space-separated, blank=all)" "")
    GUEST=$(prompt_input "Allow guest access? [yes/no]" "no")
    mkdir -p "$SHARE_PATH"
    cat >> "$CONF" <<EOF

[$SHARE_NAME]
   comment = $COMMENT
   path = $SHARE_PATH
   browseable = $BROWSEABLE
   writable = $WRITABLE
   guest ok = $GUEST
   ${VALID_USERS:+valid users = $VALID_USERS}
   create mask = 0664
   directory mask = 0775
EOF
    testparm -s 2>/dev/null && log_success "Share '$SHARE_NAME' added." || {
      log_error "Invalid Samba config. Restoring backup."
      backup=$(backup_file "$CONF")
      cp "$backup" "$CONF"
    }
    systemctl restart smbd 2>/dev/null || systemctl restart smb 2>/dev/null ;;

  "List shares")
    testparm -s 2>/dev/null ;;

  "Add Samba user")
    USERNAME=$(prompt_input "System user to add to Samba")
    id "$USERNAME" &>/dev/null || { log_error "System user not found."; exit 1; }
    log_info "Enter Samba password for $USERNAME:"
    smbpasswd -a "$USERNAME"
    smbpasswd -e "$USERNAME"
    log_success "Samba user '$USERNAME' added and enabled." ;;

  "Remove Samba user")
    USERNAME=$(prompt_input "Samba username to remove")
    smbpasswd -x "$USERNAME"
    log_success "Samba user '$USERNAME' removed." ;;

  "Restart Samba services")
    systemctl restart smbd nmbd 2>/dev/null || systemctl restart smb nmb 2>/dev/null
    log_success "Samba restarted." ;;

  "Test Samba configuration")
    testparm ;;

  "Show active connections")
    smbstatus ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
