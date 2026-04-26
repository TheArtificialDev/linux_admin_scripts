#!/usr/bin/env bash
# =============================================================================
# password_strength_audit.sh — Check password policy and strength
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Password Strength Audit"

ACTION=$(menu "Password Audit" \
  "Check system password policy (login.defs)" \
  "Check pwquality settings" \
  "Audit all user accounts for weak policies" \
  "Find accounts with no password" \
  "Find accounts with password never expiring" \
  "Test a password against policy")

case "$ACTION" in
  "Check system password policy (login.defs)")
    log_step "/etc/login.defs password settings"
    grep -E "^PASS_(MAX_DAYS|MIN_DAYS|MIN_LEN|WARN_AGE)" /etc/login.defs | \
      while IFS= read -r line; do
        KEY=$(echo "$line" | awk '{print $1}')
        VAL=$(echo "$line" | awk '{print $2}')
        case "$KEY" in
          PASS_MAX_DAYS) (( VAL > 90 )) && COLOR=$RED || COLOR=$GREEN ;;
          PASS_MIN_DAYS) (( VAL < 7 ))  && COLOR=$YELLOW || COLOR=$GREEN ;;
          PASS_MIN_LEN)  (( VAL < 8 ))  && COLOR=$RED || COLOR=$GREEN ;;
          *) COLOR=$RESET ;;
        esac
        echo -e "  ${COLOR}$KEY = $VAL${RESET}"
      done ;;

  "Check pwquality settings")
    log_step "/etc/security/pwquality.conf"
    [[ -f /etc/security/pwquality.conf ]] && \
      grep -v "^#\|^$" /etc/security/pwquality.conf | sed 's/^/  /' || \
      log_warn "pwquality.conf not found." ;;

  "Audit all user accounts for weak policies")
    log_step "Per-user password aging audit"
    printf "  ${BOLD}%-15s %-12s %-12s %-12s %-12s${RESET}\n" \
      "USER" "LAST_CHANGE" "MIN_DAYS" "MAX_DAYS" "WARN_DAYS"
    separator
    while IFS=: read -r user _ uid _; do
      (( uid < 1000 )) && continue
      [[ "$user" == "nobody" ]] && continue
      CHAGE=$(chage -l "$user" 2>/dev/null)
      LAST=$(echo "$CHAGE" | grep "Last password change" | cut -d: -f2 | tr -d ' ')
      MIN=$(echo "$CHAGE"  | grep "Minimum number"       | awk '{print $NF}')
      MAX=$(echo "$CHAGE"  | grep "Maximum number"       | awk '{print $NF}')
      WARN=$(echo "$CHAGE" | grep "Number of days of warning" | awk '{print $NF}')
      # Colorize issues
      MAX_C=$RESET; [[ "$MAX" == "99999" ]] && MAX_C=$RED
      MIN_C=$RESET; [[ "${MIN:-0}" -lt 7 ]] 2>/dev/null && MIN_C=$YELLOW
      printf "  %-15s %-12s ${MIN_C}%-12s${RESET} ${MAX_C}%-12s${RESET} %-12s\n" \
        "$user" "${LAST:-never}" "${MIN:-?}" "${MAX:-?}" "${WARN:-?}"
    done < /etc/passwd ;;

  "Find accounts with no password")
    log_step "Accounts with empty passwords"
    awk -F: '($2 == "" || $2 == "!") && $3 >= 1000 {print "  " $1}' /etc/shadow 2>/dev/null || \
      log_success "No accounts with empty passwords found." ;;

  "Find accounts with password never expiring")
    log_step "Accounts with no password expiry (MaxDays=99999 or -1)"
    while IFS=: read -r user _ uid _; do
      (( uid < 1000 )) && continue
      MAX=$(chage -l "$user" 2>/dev/null | grep "Maximum number" | awk '{print $NF}')
      if [[ "$MAX" == "99999" ]] || [[ "$MAX" == "-1" ]]; then
        echo -e "  ${YELLOW}$user${RESET} — password never expires"
      fi
    done < /etc/passwd ;;

  "Test a password against policy")
    if command -v cracklib-check &>/dev/null; then
      log_info "Enter a password to test (input is hidden):"
      TEST_PASS=$(prompt_secret "Password to test")
      echo "$TEST_PASS" | cracklib-check
    elif command -v pwscore &>/dev/null; then
      log_info "Enter a password to test:"
      TEST_PASS=$(prompt_secret "Password to test")
      echo "$TEST_PASS" | pwscore
    else
      log_warn "Install cracklib or libpwquality-tools for password testing."
    fi ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
