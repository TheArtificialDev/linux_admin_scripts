#!/usr/bin/env bash
# =============================================================================
# backup_health_checker.sh — Verify backup integrity, age, and size
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Backup Health Checker"

BACKUP_DIR=$(prompt_input "Backup directory to check" "/backup")
MAX_AGE_DAYS=$(prompt_input "Alert if newest backup is older than N days" "2")
MIN_SIZE_MB=$(prompt_input "Alert if backup is smaller than N MB (0=skip)" "100")

[[ ! -d "$BACKUP_DIR" ]] && { log_error "Directory not found: $BACKUP_DIR"; exit 1; }

log_step "Scanning backups in $BACKUP_DIR..."

PASS=0; WARN=0; FAIL=0
NOW=$(date +%s)

while IFS= read -r file; do
  [[ -z "$file" ]] && continue
  BASENAME=$(basename "$file")
  MOD_TIME=$(stat -c '%Y' "$file" 2>/dev/null || echo 0)
  AGE_DAYS=$(( (NOW - MOD_TIME) / 86400 ))
  SIZE_MB=$(du -sm "$file" 2>/dev/null | cut -f1)

  STATUS="${GREEN}OK${RESET}"
  ISSUES=()

  # Check age
  if (( AGE_DAYS > MAX_AGE_DAYS )); then
    ISSUES+=("age: ${AGE_DAYS}d > ${MAX_AGE_DAYS}d limit")
    STATUS="${YELLOW}WARN${RESET}"
    (( WARN++ ))
  fi

  # Check size
  if [[ "$MIN_SIZE_MB" -gt 0 ]] && (( SIZE_MB < MIN_SIZE_MB )); then
    ISSUES+=("size: ${SIZE_MB}MB < ${MIN_SIZE_MB}MB expected")
    STATUS="${RED}FAIL${RESET}"
    (( FAIL++ ))
  fi

  # Verify checksum if available
  CHECKSUM_FILE="${file}.sha256"
  if [[ -f "$CHECKSUM_FILE" ]]; then
    if sha256sum -c "$CHECKSUM_FILE" --status 2>/dev/null; then
      ISSUES+=()
    else
      ISSUES+=("CHECKSUM MISMATCH")
      STATUS="${RED}FAIL${RESET}"
      (( FAIL++ ))
    fi
  fi

  [[ ${#ISSUES[@]} -eq 0 ]] && (( PASS++ ))

  printf "  %b %-45s ${DIM}%dMB  %dd old${RESET}" \
    "$STATUS" "$BASENAME" "$SIZE_MB" "$AGE_DAYS"
  [[ ${#ISSUES[@]} -gt 0 ]] && printf "  ${YELLOW}[%s]${RESET}" "$(IFS='; '; echo "${ISSUES[*]}")"
  echo ""

done < <(find "$BACKUP_DIR" -maxdepth 2 -type f \( -name "*.tar*" -o -name "*.sql*" -o -name "*.pgdump" \) | sort -r)

separator
echo -e "  ${GREEN}PASS${RESET}: $PASS"
echo -e "  ${YELLOW}WARN${RESET}: $WARN"
echo -e "  ${RED}FAIL${RESET}: $FAIL"

[[ "$FAIL" -gt 0 ]] && exit 1 || log_success "Backup health check complete."
