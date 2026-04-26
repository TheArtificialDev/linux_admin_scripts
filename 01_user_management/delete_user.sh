#!/usr/bin/env bash
# =============================================================================
# delete_user.sh — Safely delete a Linux user account
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Delete User Account"

USERNAME="${1:-}"
[[ -z "$USERNAME" ]] && USERNAME=$(prompt_input "Username to delete")
require_var "Username" "$USERNAME"

if ! id "$USERNAME" &>/dev/null; then
  log_error "User '$USERNAME' does not exist."
  exit 1
fi

# Safety check — don't delete root or current user
if [[ "$USERNAME" == "root" ]]; then
  log_error "Refusing to delete the root account."
  exit 1
fi
if [[ "$USERNAME" == "$(whoami)" ]]; then
  log_error "Refusing to delete your own account."
  exit 1
fi

# Show what we're about to do
log_step "User details"
id "$USERNAME"
HOME_DIR=$(getent passwd "$USERNAME" | cut -d: -f6)
echo -e "  Home dir : ${BOLD}$HOME_DIR${RESET}"
echo -e "  Mail     : ${BOLD}/var/mail/$USERNAME${RESET}"

# Kill active sessions?
ACTIVE_PROCS=$(pgrep -u "$USERNAME" 2>/dev/null | wc -l)
if [[ "$ACTIVE_PROCS" -gt 0 ]]; then
  log_warn "User '$USERNAME' has $ACTIVE_PROCS active process(es)."
  if confirm "Kill all processes for '$USERNAME' before deletion?" "y"; then
    pkill -u "$USERNAME" 2>/dev/null || true
    sleep 1
    log_success "Processes killed."
  fi
fi

# Options
REMOVE_HOME=false
REMOVE_MAIL=false
if confirm "Remove home directory ($HOME_DIR)?"; then REMOVE_HOME=true; fi
if confirm "Remove mail spool (/var/mail/$USERNAME)?"; then REMOVE_MAIL=true; fi

log_step "Confirm deletion"
echo -e "${RED}${BOLD}This will permanently delete user '$USERNAME'.${RESET}"
confirm "Proceed with deletion?" "n" || { log_info "Aborted."; exit 0; }

# Delete
USERDEL_ARGS=()
[[ "$REMOVE_HOME" == true ]] && USERDEL_ARGS+=(-r)
userdel "${USERDEL_ARGS[@]}" "$USERNAME"
log_success "User '$USERNAME' deleted."

if [[ "$REMOVE_MAIL" == true ]] && [[ -f "/var/mail/$USERNAME" ]]; then
  rm -f "/var/mail/$USERNAME"
  log_success "Mail spool removed."
fi

# Remove from sudoers if present
if [[ -f "/etc/sudoers.d/$USERNAME" ]]; then
  rm -f "/etc/sudoers.d/$USERNAME"
  log_info "Removed sudoers file for $USERNAME."
fi

log_success "User '$USERNAME' fully removed."
