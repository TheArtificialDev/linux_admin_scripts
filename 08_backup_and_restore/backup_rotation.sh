#!/usr/bin/env bash
# =============================================================================
# backup_rotation.sh — Rotate backups keeping daily/weekly/monthly copies
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Backup Rotation"

BACKUP_DIR=$(prompt_input "Backup directory to rotate" "/backup")
KEEP_DAILY=$(prompt_input "Keep this many daily backups" "7")
KEEP_WEEKLY=$(prompt_input "Keep this many weekly backups" "4")
KEEP_MONTHLY=$(prompt_input "Keep this many monthly backups" "6")
DRY_RUN_MODE=$(prompt_input "Dry-run (preview only)? [y/n]" "y")

log_info "Policy: ${KEEP_DAILY}d daily | ${KEEP_WEEKLY}w weekly | ${KEEP_MONTHLY}m monthly"

[[ ! -d "$BACKUP_DIR" ]] && { log_error "Directory not found: $BACKUP_DIR"; exit 1; }

# List all backup files/dirs sorted by date
ALL_BACKUPS=$(ls -t "$BACKUP_DIR" 2>/dev/null)
COUNT=$(echo "$ALL_BACKUPS" | grep -c . || true)
log_info "Total backups found: $COUNT"

NOW=$(date +%s)
DAILY_KEPT=0; WEEKLY_KEPT=0; MONTHLY_KEPT=0; REMOVED=0

echo ""
while IFS= read -r backup; do
  [[ -z "$backup" ]] && continue
  FULL_PATH="$BACKUP_DIR/$backup"
  MOD_TIME=$(stat -c '%Y' "$FULL_PATH" 2>/dev/null || date +%s)
  AGE_DAYS=$(( (NOW - MOD_TIME) / 86400 ))
  WEEK_NUM=$(date -d "@$MOD_TIME" +%V 2>/dev/null || date +%V)
  MONTH_NUM=$(date -d "@$MOD_TIME" +%Y%m 2>/dev/null || date +%Y%m)

  KEEP=false

  if (( DAILY_KEPT < KEEP_DAILY )); then
    KEEP=true; (( DAILY_KEPT++ ))
    printf "  ${GREEN}KEEP-DAILY  ${RESET} %s (age: %dd)\n" "$backup" "$AGE_DAYS"
  elif (( WEEKLY_KEPT < KEEP_WEEKLY )); then
    KEEP=true; (( WEEKLY_KEPT++ ))
    printf "  ${CYAN}KEEP-WEEKLY ${RESET} %s (week: %s)\n" "$backup" "$WEEK_NUM"
  elif (( MONTHLY_KEPT < KEEP_MONTHLY )); then
    KEEP=true; (( MONTHLY_KEPT++ ))
    printf "  ${BLUE}KEEP-MONTHLY${RESET} %s (month: %s)\n" "$backup" "$MONTH_NUM"
  fi

  if [[ "$KEEP" == false ]]; then
    printf "  ${RED}REMOVE      ${RESET} %s (age: %dd)\n" "$backup" "$AGE_DAYS"
    if [[ "$DRY_RUN_MODE" =~ ^[Nn]$ ]]; then
      rm -rf "$FULL_PATH" 2>/dev/null && (( REMOVED++ ))
    else
      (( REMOVED++ ))
    fi
  fi
done <<< "$ALL_BACKUPS"

separator
echo -e "  Daily kept  : $DAILY_KEPT / $KEEP_DAILY"
echo -e "  Weekly kept : $WEEKLY_KEPT / $KEEP_WEEKLY"
echo -e "  Monthly kept: $MONTHLY_KEPT / $KEEP_MONTHLY"
[[ "$DRY_RUN_MODE" =~ ^[Yy]$ ]] && \
  echo -e "  Would remove: ${RED}$REMOVED${RESET} ${DIM}(dry-run, no files deleted)${RESET}" || \
  echo -e "  Removed     : ${RED}$REMOVED${RESET}"

log_success "Rotation complete."
