#!/usr/bin/env bash
# =============================================================================
# lock_unlock_user.sh — Toggle user account lock/unlock with audit log
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

AUDIT_LOG="/var/log/admin_user_lock.log"

log_header "Lock / Unlock User Account"

USERNAME="${1:-}"
[[ -z "$USERNAME" ]] && USERNAME=$(prompt_input "Username")
require_var "Username" "$USERNAME"

if ! id "$USERNAME" &>/dev/null; then
  log_error "User '$USERNAME' does not exist."
  exit 1
fi

# Detect current lock status
STATUS=$(passwd -S "$USERNAME" 2>/dev/null | awk '{print $2}')
# P = password set, L = locked, NP = no password
case "$STATUS" in
  L|LK) LOCKED=true ;;
  *)    LOCKED=false ;;
esac

echo -e "\nCurrent status for ${BOLD}$USERNAME${RESET}: "
if [[ "$LOCKED" == true ]]; then
  echo -e "  ${RED}● LOCKED${RESET}"
else
  echo -e "  ${GREEN}● UNLOCKED${RESET}"
fi

ACTION=$(menu "Select action" "Lock account" "Unlock account" "Show status only")
case "$ACTION" in
  "Lock account")
    if [[ "$LOCKED" == true ]]; then
      log_warn "Account is already locked."
    else
      REASON=$(prompt_input "Reason for locking (for audit log)" "Administrative action")
      passwd -l "$USERNAME"
      log_success "Account '$USERNAME' locked."
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] LOCK   $USERNAME by $(whoami) — Reason: $REASON" >> "$AUDIT_LOG"
    fi
    ;;
  "Unlock account")
    if [[ "$LOCKED" == false ]]; then
      log_warn "Account is already unlocked."
    else
      REASON=$(prompt_input "Reason for unlocking (for audit log)" "Administrative action")
      passwd -u "$USERNAME"
      log_success "Account '$USERNAME' unlocked."
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] UNLOCK $USERNAME by $(whoami) — Reason: $REASON" >> "$AUDIT_LOG"
    fi
    ;;
  "Show status only")
    passwd -S "$USERNAME"
    ;;
  exit) log_info "Aborted."; exit 0 ;;
esac

log_info "Audit log: $AUDIT_LOG"
