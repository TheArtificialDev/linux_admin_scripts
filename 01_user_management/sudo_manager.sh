#!/usr/bin/env bash
# =============================================================================
# sudo_manager.sh — Manage sudo privileges interactively
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Sudo Privilege Manager"

SUDOERS_DIR="/etc/sudoers.d"

list_sudo_users() {
  log_step "Current sudo users"
  echo -e "${BOLD}  From /etc/group (sudo/wheel):${RESET}"
  getent group sudo 2>/dev/null | awk -F: '{print "  sudo group: "$4}' | tr ',' '\n' | grep -v '^  sudo group: $' || true
  getent group wheel 2>/dev/null | awk -F: '{print "  wheel group: "$4}' | tr ',' '\n' | grep -v '^  wheel group: $' || true

  echo -e "\n${BOLD}  From $SUDOERS_DIR:${RESET}"
  if ls "$SUDOERS_DIR"/* &>/dev/null; then
    for f in "$SUDOERS_DIR"/*; do
      echo -e "  ${DIM}$f${RESET}"
      grep -v '^#' "$f" | grep -v '^$' | sed 's/^/    /'
    done
  else
    echo "  <none>"
  fi
}

grant_sudo() {
  local username
  username=$(prompt_input "Username to grant sudo")
  require_var "Username" "$username"
  if ! id "$username" &>/dev/null; then log_error "User not found."; return 1; fi

  local method
  method=$(menu "Grant method" "Add to sudo/wheel group" "Create sudoers.d entry" "Grant nopasswd sudo")

  case "$method" in
    "Add to sudo/wheel group")
      if getent group sudo &>/dev/null; then
        usermod -aG sudo "$username"; log_success "Added to sudo group."
      elif getent group wheel &>/dev/null; then
        usermod -aG wheel "$username"; log_success "Added to wheel group."
      else
        log_error "Neither sudo nor wheel group found."
      fi
      ;;
    "Create sudoers.d entry")
      CMDS=$(prompt_input "Allowed commands (ALL or /path/cmd1,/path/cmd2)" "ALL")
      HOSTS=$(prompt_input "Hosts (ALL for any)" "ALL")
      local sfile="$SUDOERS_DIR/$username"
      echo "$username $HOSTS=(ALL:ALL) $CMDS" > "$sfile"
      chmod 440 "$sfile"
      visudo -c -f "$sfile" && log_success "Sudoers file created: $sfile" || { rm -f "$sfile"; log_error "Invalid sudoers syntax — rolled back."; }
      ;;
    "Grant nopasswd sudo")
      local sfile="$SUDOERS_DIR/${username}_nopasswd"
      echo "$username ALL=(ALL) NOPASSWD:ALL" > "$sfile"
      chmod 440 "$sfile"
      visudo -c -f "$sfile" && log_success "NOPASSWD sudo granted to $username." || { rm -f "$sfile"; log_error "Invalid sudoers syntax."; }
      ;;
    exit) return 0 ;;
  esac
}

revoke_sudo() {
  local username
  username=$(prompt_input "Username to revoke sudo from")
  if ! id "$username" &>/dev/null; then log_error "User not found."; return 1; fi

  # Remove from groups
  for grp in sudo wheel; do
    if getent group "$grp" &>/dev/null && id -nG "$username" | grep -qw "$grp"; then
      gpasswd -d "$username" "$grp" 2>/dev/null && log_success "Removed from $grp group."
    fi
  done

  # Remove sudoers.d files
  for f in "$SUDOERS_DIR/${username}" "$SUDOERS_DIR/${username}_nopasswd"; do
    if [[ -f "$f" ]]; then
      rm -f "$f"
      log_success "Removed: $f"
    fi
  done

  log_success "Sudo access revoked for $username."
}

ACTION=$(menu "Sudo Manager" \
  "List sudo users" \
  "Grant sudo access" \
  "Revoke sudo access" \
  "Edit sudoers file (visudo)")

case "$ACTION" in
  "List sudo users")         list_sudo_users ;;
  "Grant sudo access")       grant_sudo ;;
  "Revoke sudo access")      revoke_sudo ;;
  "Edit sudoers file (visudo)") visudo ;;
  exit) log_info "Aborted."; exit 0 ;;
esac
