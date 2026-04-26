#!/usr/bin/env bash
# =============================================================================
# expire_inactive_accounts.sh — Find and lock accounts inactive for N days
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Expire Inactive Accounts"

THRESHOLD=$(prompt_input "Lock accounts inactive for how many days?" "90")
DRY_RUN_MODE=$(prompt_input "Dry-run (preview only, no changes)? [y/n]" "y")
AUDIT_LOG="/var/log/admin_inactive_accounts.log"

log_step "Scanning user accounts..."
NOW=$(date +%s)

LOCKED=0; SKIPPED=0

while IFS=: read -r user _ uid _ _ home _; do
  (( uid < 1000 )) && continue
  [[ "$user" == "nobody" ]] && continue

  # Check lastlog
  LAST_RAW=$(lastlog -u "$user" 2>/dev/null | tail -1)
  if echo "$LAST_RAW" | grep -qi "never"; then
    LAST_TS=0
  else
    LAST_DATE=$(echo "$LAST_RAW" | awk '{print $4,$5,$6,$7,$8}' | xargs -I{} date -d "{}" +%s 2>/dev/null || true)
    LAST_TS="${LAST_DATE:-0}"
  fi

  if [[ "$LAST_TS" -eq 0 ]]; then
    INACTIVE_DAYS="never logged in"
    INACTIVE_NUM=99999
  else
    INACTIVE_NUM=$(( (NOW - LAST_TS) / 86400 ))
    INACTIVE_DAYS="${INACTIVE_NUM} days"
  fi

  if (( INACTIVE_NUM >= THRESHOLD )); then
    STATUS=$(passwd -S "$user" 2>/dev/null | awk '{print $2}')
    if [[ "$STATUS" == "L" ]] || [[ "$STATUS" == "LK" ]]; then
      echo -e "  ${DIM}$user — already locked (inactive: $INACTIVE_DAYS)${RESET}"
      (( SKIPPED++ ))
      continue
    fi

    if [[ "$DRY_RUN_MODE" =~ ^[Yy]$ ]]; then
      echo -e "  ${YELLOW}[DRY-RUN]${RESET} Would lock: ${BOLD}$user${RESET} (inactive: $INACTIVE_DAYS)"
    else
      passwd -l "$user"
      echo "[$(date '+%Y-%m-%d %H:%M:%S')] LOCKED $user — inactive $INACTIVE_DAYS" >> "$AUDIT_LOG"
      echo -e "  ${RED}Locked${RESET}: $user (inactive: $INACTIVE_DAYS)"
      (( LOCKED++ ))
    fi
  fi
done < /etc/passwd

separator
echo -e "  Threshold : ${BOLD}${THRESHOLD} days${RESET}"
echo -e "  Locked    : ${RED}$LOCKED${RESET}"
echo -e "  Skipped   : ${DIM}$SKIPPED${RESET} (already locked)"
[[ "$DRY_RUN_MODE" =~ ^[Nn]$ ]] && log_info "Audit log: $AUDIT_LOG"
log_success "Scan complete."
