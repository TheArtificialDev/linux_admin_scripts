#!/usr/bin/env bash
# =============================================================================
# password_policy.sh — Set password aging, complexity, and expiry per user
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Password Policy Manager"

USERNAME="${1:-}"
[[ -z "$USERNAME" ]] && USERNAME=$(prompt_input "Username (leave blank for system-wide policy)" "")

if [[ -n "$USERNAME" ]] && ! id "$USERNAME" &>/dev/null; then
  log_error "User '$USERNAME' does not exist."
  exit 1
fi

ACTION=$(menu "Select action" \
  "View current policy" \
  "Set password expiry" \
  "Force password change on next login" \
  "Set account expiry date" \
  "Configure system-wide pwquality policy" \
  "Show all users with expired passwords")

case "$ACTION" in
  "View current policy")
    if [[ -n "$USERNAME" ]]; then
      log_step "Password aging info for $USERNAME"
      chage -l "$USERNAME"
    else
      log_step "System-wide pwquality settings"
      [[ -f /etc/security/pwquality.conf ]] && cat /etc/security/pwquality.conf || log_warn "pwquality.conf not found."
    fi
    ;;

  "Set password expiry")
    [[ -z "$USERNAME" ]] && USERNAME=$(prompt_input "Username")
    MAX_DAYS=$(prompt_input "Maximum password age (days)" "90")
    MIN_DAYS=$(prompt_input "Minimum days before password change" "7")
    WARN_DAYS=$(prompt_input "Days warning before expiry" "14")
    chage -M "$MAX_DAYS" -m "$MIN_DAYS" -W "$WARN_DAYS" "$USERNAME"
    log_success "Password policy updated for $USERNAME."
    chage -l "$USERNAME"
    ;;

  "Force password change on next login")
    [[ -z "$USERNAME" ]] && USERNAME=$(prompt_input "Username")
    chage -d 0 "$USERNAME"
    log_success "User '$USERNAME' must change password at next login."
    ;;

  "Set account expiry date")
    [[ -z "$USERNAME" ]] && USERNAME=$(prompt_input "Username")
    EXPIRY=$(prompt_input "Account expiry date (YYYY-MM-DD, blank to never expire)" "")
    if [[ -z "$EXPIRY" ]]; then
      chage -E -1 "$USERNAME"
      log_success "Account expiry cleared — never expires."
    else
      chage -E "$EXPIRY" "$USERNAME"
      log_success "Account '$USERNAME' will expire on $EXPIRY."
    fi
    ;;

  "Configure system-wide pwquality policy")
    PWQCONF="/etc/security/pwquality.conf"
    if [[ ! -f "$PWQCONF" ]]; then
      log_warn "$PWQCONF not found. Installing libpwquality..."
      check_deps pwquality
    fi
    backup_file "$PWQCONF"

    MIN_LEN=$(prompt_input "Minimum password length" "12")
    DCREDIT=$(prompt_input "Required digits (negative = minimum)" "-1")
    UCREDIT=$(prompt_input "Required uppercase letters (negative = minimum)" "-1")
    LCREDIT=$(prompt_input "Required lowercase letters (negative = minimum)" "-1")
    OCREDIT=$(prompt_input "Required special chars (negative = minimum)" "-1")
    RETRY=$(prompt_input "Number of retries" "3")

    cat > "$PWQCONF" <<EOF
# pwquality.conf — managed by password_policy.sh on $(date)
minlen = $MIN_LEN
dcredit = $DCREDIT
ucredit = $UCREDIT
lcredit = $LCREDIT
ocredit = $OCREDIT
retry = $RETRY
EOF
    log_success "System-wide password policy updated: $PWQCONF"
    ;;

  "Show all users with expired passwords")
    log_step "Users with expired passwords"
    while IFS=: read -r user _; do
      [[ "$user" =~ ^# ]] && continue
      expiry=$(chage -l "$user" 2>/dev/null | grep "Password expires" | cut -d: -f2 | tr -d ' ')
      if [[ "$expiry" == "passwordmustbechanged" ]] || [[ "$expiry" == "never" ]]; then
        continue
      fi
      exp_ts=$(date -d "$expiry" +%s 2>/dev/null || true)
      now_ts=$(date +%s)
      if [[ -n "$exp_ts" ]] && (( exp_ts < now_ts )); then
        echo -e "  ${RED}EXPIRED${RESET}  $user  (expired: $expiry)"
      fi
    done < /etc/passwd
    log_success "Scan complete."
    ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
