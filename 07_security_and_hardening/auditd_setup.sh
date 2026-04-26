#!/usr/bin/env bash
# =============================================================================
# auditd_setup.sh — Configure auditd rules for login, file, command auditing
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "auditd Setup"

RULES_FILE="/etc/audit/rules.d/admin_hardening.rules"

ensure_auditd() {
  if ! command -v auditctl &>/dev/null; then
    log_info "Installing auditd..."
    detect_distro
    [[ "$PKG_MGR" == "apt" ]] && apt-get install -y auditd audispd-plugins || $PKG_INSTALL audit
    systemctl enable --now auditd
    log_success "auditd installed."
  fi
}

ACTION=$(menu "auditd Manager" \
  "Show current rules" \
  "Apply CIS hardening ruleset" \
  "Add file watch rule" \
  "Add command execution rule" \
  "Add user activity rule" \
  "View audit logs" \
  "Search audit logs" \
  "Generate audit report")

case "$ACTION" in
  "Show current rules")
    ensure_auditd
    auditctl -l 2>/dev/null | sed 's/^/  /' ;;

  "Apply CIS hardening ruleset")
    ensure_auditd
    mkdir -p /etc/audit/rules.d
    cat > "$RULES_FILE" <<'RULES'
# Delete existing rules
-D
# Buffer size
-b 8192
# Failure mode (2 = panic)
-f 1

## Audit self
-w /etc/audit/ -p wa -k audit_change
-w /sbin/auditctl -p x -k audit_tools
-w /sbin/auditd -p x -k audit_tools

## Time changes
-a always,exit -F arch=b64 -S adjtimex -S settimeofday -k time_change
-a always,exit -F arch=b32 -S adjtimex -S settimeofday -S stime -k time_change
-w /etc/localtime -p wa -k time_change

## User/Group modifications
-w /etc/group -p wa -k identity
-w /etc/passwd -p wa -k identity
-w /etc/gshadow -p wa -k identity
-w /etc/shadow -p wa -k identity
-w /etc/security/opasswd -p wa -k identity

## Logins
-w /var/log/faillog -p wa -k logins
-w /var/log/lastlog -p wa -k logins
-w /var/log/tallylog -p wa -k logins

## Sudo usage
-w /etc/sudoers -p wa -k sudoers_change
-w /etc/sudoers.d/ -p wa -k sudoers_change

## Privileged command execution
-a always,exit -F path=/usr/bin/sudo -F perm=x -F auid>=1000 -F auid!=4294967295 -k privileged

## File deletion
-a always,exit -F arch=b64 -S unlink -S unlinkat -S rename -S renameat -F auid>=1000 -F auid!=4294967295 -k delete
-a always,exit -F arch=b32 -S unlink -S unlinkat -S rename -S renameat -F auid>=1000 -F auid!=4294967295 -k delete

## Modules
-w /sbin/insmod -p x -k modules
-w /sbin/rmmod -p x -k modules
-w /sbin/modprobe -p x -k modules

## Network config changes
-a always,exit -F arch=b64 -S sethostname -S setdomainname -k network_config
-w /etc/hosts -p wa -k network_config

## Make config immutable (requires reboot to change rules)
# -e 2
RULES
    augenrules --load 2>/dev/null || auditctl -R "$RULES_FILE"
    log_success "CIS audit ruleset applied." ;;

  "Add file watch rule")
    FILE_PATH=$(prompt_input "File or directory to watch")
    PERMS=$(prompt_input "Permissions to watch (r/w/x/a, or combination like wa)" "wa")
    KEY=$(prompt_input "Key label" "file_watch")
    echo "-w $FILE_PATH -p $PERMS -k $KEY" >> "$RULES_FILE"
    auditctl -w "$FILE_PATH" -p "$PERMS" -k "$KEY"
    log_success "Watch rule added for $FILE_PATH." ;;

  "Add command execution rule")
    CMD_PATH=$(prompt_input "Full path to command (e.g. /usr/bin/wget)")
    KEY=$(prompt_input "Key label" "cmd_watch")
    echo "-a always,exit -F path=${CMD_PATH} -F perm=x -k ${KEY}" >> "$RULES_FILE"
    auditctl -a always,exit -F path="$CMD_PATH" -F perm=x -k "$KEY"
    log_success "Execution watch added for $CMD_PATH." ;;

  "Add user activity rule")
    UID_MIN=$(prompt_input "Minimum UID to audit (e.g. 1000)" "1000")
    KEY=$(prompt_input "Key label" "user_activity")
    echo "-a always,exit -F arch=b64 -S execve -F auid>=${UID_MIN} -F auid!=4294967295 -k ${KEY}" >> "$RULES_FILE"
    auditctl -a always,exit -F arch=b64 -S execve -F auid>="$UID_MIN" -k "$KEY"
    log_success "User activity rule added for UID >= $UID_MIN." ;;

  "View audit logs")
    LINES=$(prompt_input "Lines to show" "50")
    ausearch -ts today 2>/dev/null | tail -"$LINES" | sed 's/^/  /' ;;

  "Search audit logs")
    KEY=$(prompt_input "Key to search (e.g. identity, logins, sudo)" "")
    USER=$(prompt_input "Filter by user (leave blank)" "")
    SINCE=$(prompt_input "Since (e.g. recent, today, yesterday)" "today")
    ARGS=("-ts" "$SINCE")
    [[ -n "$KEY" ]] && ARGS+=("-k" "$KEY")
    [[ -n "$USER" ]] && ARGS+=("-ua" "$USER")
    ausearch "${ARGS[@]}" 2>/dev/null | aureport 2>/dev/null || ausearch "${ARGS[@]}" ;;

  "Generate audit report")
    aureport 2>/dev/null | head -50
    separator
    log_step "Failed authentication report"
    aureport -au -f 2>/dev/null ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
