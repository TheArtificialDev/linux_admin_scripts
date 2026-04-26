#!/usr/bin/env bash
# =============================================================================
# disaster_recovery_test.sh — Simulate restore and verify data integrity
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Disaster Recovery Test"

log_warn "This test restores a backup to an isolated staging area and verifies its integrity."
log_info "No production data will be modified."

BACKUP_FILE=$(prompt_input "Backup file to test (full path)")
[[ ! -f "$BACKUP_FILE" ]] && { log_error "File not found: $BACKUP_FILE"; exit 1; }

STAGING_DIR=$(prompt_input "Staging restore directory" "/tmp/dr_test_$$")
mkdir -p "$STAGING_DIR"

REPORT="/tmp/dr_test_$(date +%Y%m%d_%H%M%S).txt"
PASS=0; FAIL=0

run_test() {
  local name="$1" cmd="$2"
  if eval "$cmd" &>/dev/null; then
    echo -e "  ${GREEN}[PASS]${RESET} $name"
    echo "[PASS] $name" >> "$REPORT"
    (( PASS++ ))
  else
    echo -e "  ${RED}[FAIL]${RESET} $name"
    echo "[FAIL] $name" >> "$REPORT"
    (( FAIL++ ))
  fi
}

{
echo "Disaster Recovery Test — $(date)"
echo "Backup: $BACKUP_FILE"
echo ""

log_step "Test 1: Backup file exists and is readable"
run_test "Backup file accessible" "[[ -f '$BACKUP_FILE' && -r '$BACKUP_FILE' ]]"

log_step "Test 2: Checksum verification"
CHECKSUM_FILE="${BACKUP_FILE}.sha256"
if [[ -f "$CHECKSUM_FILE" ]]; then
  run_test "SHA256 checksum valid" "sha256sum -c '$CHECKSUM_FILE' --status"
else
  echo -e "  ${YELLOW}[SKIP]${RESET} No checksum file — skipping integrity check"
  echo "[SKIP] No checksum file" >> "$REPORT"
fi

log_step "Test 3: Archive can be read"
case "${BACKUP_FILE##*.}" in
  gz|tgz) run_test "gzip archive readable" "gzip -t '$BACKUP_FILE'" ;;
  bz2)    run_test "bzip2 archive readable" "bzip2 -t '$BACKUP_FILE'" ;;
  xz)     run_test "xz archive readable" "xz -t '$BACKUP_FILE'" ;;
esac

log_step "Test 4: Restore to staging area"
spinner_start "Restoring..."
if tar -xaf "$BACKUP_FILE" -C "$STAGING_DIR" --keep-newer-files 2>/dev/null; then
  spinner_stop; run_test "Archive extraction successful" "true"
else
  spinner_stop; run_test "Archive extraction" "false"
fi

log_step "Test 5: Verify restored file count"
RESTORED_COUNT=$(find "$STAGING_DIR" -type f 2>/dev/null | wc -l)
run_test "At least 1 file restored ($RESTORED_COUNT files)" "[[ $RESTORED_COUNT -gt 0 ]]"

log_step "Test 6: Check for critical files"
CRITICAL_FILES=("/etc/passwd" "/etc/fstab" "/etc/hostname")
for cf in "${CRITICAL_FILES[@]}"; do
  STAGED="${STAGING_DIR}${cf}"
  run_test "Critical file present: $cf" "[[ -f '$STAGED' ]]"
done

log_step "Test 7: Verify staging directory size is reasonable"
STAGING_SIZE_MB=$(du -sm "$STAGING_DIR" 2>/dev/null | cut -f1)
BACKUP_SIZE_MB=$(du -sm "$BACKUP_FILE" 2>/dev/null | cut -f1)
run_test "Restored size > backup size ($STAGING_SIZE_MB > $BACKUP_SIZE_MB MB)" \
  "[[ $STAGING_SIZE_MB -gt $BACKUP_SIZE_MB ]]"

} | tee "$REPORT"

separator
echo -e "\n  ${BOLD}DR Test Results:${RESET}"
echo -e "  ${GREEN}PASSED${RESET}: $PASS"
echo -e "  ${RED}FAILED${RESET}: $FAIL"
echo -e "  Report : $REPORT"
echo -e "  Staging: $STAGING_DIR"

if confirm "Clean up staging directory?"; then
  rm -rf "$STAGING_DIR"
  log_success "Staging directory removed."
fi

[[ "$FAIL" -gt 0 ]] && exit 1 || log_success "DR test passed!"
