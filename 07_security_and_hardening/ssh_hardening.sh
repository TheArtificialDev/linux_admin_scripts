#!/usr/bin/env bash
# =============================================================================
# ssh_hardening.sh — Apply CIS-aligned sshd_config hardening with backup
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
SSHD_CONF="/etc/ssh/sshd_config"

log_header "SSH Server Hardening"

[[ ! -f "$SSHD_CONF" ]] && { log_error "sshd_config not found. Is SSH installed?"; exit 1; }

BACKUP=$(backup_file "$SSHD_CONF")
log_info "Backup: $BACKUP"

log_step "Current configuration review"
grep -v "^#\|^$" "$SSHD_CONF" | sed 's/^/  /'

log_step "Hardening configuration"

# Gather admin preferences
PERMIT_ROOT=$(prompt_input "PermitRootLogin (no/prohibit-password/yes)" "no")
ALLOW_USERS=$(prompt_input "AllowUsers (space-separated, leave blank to skip)" "")
ALLOW_GROUPS=$(prompt_input "AllowGroups (leave blank to skip)" "")
PORT=$(prompt_input "SSH port (change from 22 for security)" "22")
MAX_TRIES=$(prompt_input "MaxAuthTries" "3")
MAX_SESSIONS=$(prompt_input "MaxSessions" "4")
CLIENT_ALIVE=$(prompt_input "ClientAliveInterval (seconds, 0=disabled)" "300")
CLIENT_ALIVE_COUNT=$(prompt_input "ClientAliveCountMax" "2")

set_sshd() {
  local key="$1" value="$2"
  if grep -qiE "^\s*#?\s*${key}" "$SSHD_CONF"; then
    sed -i -E "s/^\s*#?\s*${key}.*/${key} ${value}/" "$SSHD_CONF"
  else
    echo "${key} ${value}" >> "$SSHD_CONF"
  fi
}

# Apply hardening settings
declare -A SETTINGS=(
  ["Protocol"]="2"
  ["Port"]="$PORT"
  ["PermitRootLogin"]="$PERMIT_ROOT"
  ["MaxAuthTries"]="$MAX_TRIES"
  ["MaxSessions"]="$MAX_SESSIONS"
  ["PasswordAuthentication"]="no"
  ["PubkeyAuthentication"]="yes"
  ["AuthorizedKeysFile"]=".ssh/authorized_keys"
  ["PermitEmptyPasswords"]="no"
  ["ChallengeResponseAuthentication"]="no"
  ["KerberosAuthentication"]="no"
  ["GSSAPIAuthentication"]="no"
  ["X11Forwarding"]="no"
  ["PrintLastLog"]="yes"
  ["TCPKeepAlive"]="no"
  ["ClientAliveInterval"]="$CLIENT_ALIVE"
  ["ClientAliveCountMax"]="$CLIENT_ALIVE_COUNT"
  ["LoginGraceTime"]="60"
  ["Banner"]="/etc/issue.net"
  ["LogLevel"]="VERBOSE"
  ["Subsystem"]="sftp /usr/lib/openssh/sftp-server"
)

for key in "${!SETTINGS[@]}"; do
  set_sshd "$key" "${SETTINGS[$key]}"
done

[[ -n "$ALLOW_USERS" ]] && set_sshd "AllowUsers" "$ALLOW_USERS"
[[ -n "$ALLOW_GROUPS" ]] && set_sshd "AllowGroups" "$ALLOW_GROUPS"

# Create warning banner
cat > /etc/issue.net <<'EOF'
*********************************************************************
*  UNAUTHORIZED ACCESS IS PROHIBITED                               *
*  This system is for authorized users only.                       *
*  All activity is monitored and logged.                           *
*********************************************************************
EOF

log_step "Validating configuration..."
if sshd -t 2>&1; then
  log_success "Configuration valid."
  if confirm "Restart sshd to apply changes?"; then
    systemctl restart sshd 2>/dev/null || service ssh restart 2>/dev/null
    log_success "sshd restarted."
    log_warn "If you changed the port, make sure to update your firewall rules!"
    log_warn "Current SSH port: $PORT"
  fi
else
  log_error "Configuration error! Restoring backup..."
  cp "$BACKUP" "$SSHD_CONF"
  log_warn "Backup restored. Review the error above."
  exit 1
fi
