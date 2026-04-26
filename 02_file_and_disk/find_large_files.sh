#!/usr/bin/env bash
# =============================================================================
# find_large_files.sh — Find files over N MB with interactive delete option
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Find Large Files"

SEARCH_PATH=$(prompt_input "Search path" "/")
MIN_MB=$(prompt_input "Minimum file size in MB" "100")
MAX_RESULTS=$(prompt_input "Max results to show" "50")

log_step "Scanning for files larger than ${MIN_MB}MB in $SEARCH_PATH..."
spinner_start "Scanning..."

TMPFILE=$(mktemp)
find "$SEARCH_PATH" -xdev -type f -size +"${MIN_MB}M" 2>/dev/null \
  -exec du -sh {} + 2>/dev/null | sort -rh | head -"$MAX_RESULTS" > "$TMPFILE"
spinner_stop

TOTAL=$(wc -l < "$TMPFILE")
if [[ "$TOTAL" -eq 0 ]]; then
  log_info "No files found larger than ${MIN_MB}MB in $SEARCH_PATH."
  rm -f "$TMPFILE"
  exit 0
fi

log_success "Found $TOTAL large file(s):"
nl "$TMPFILE"
separator

if confirm "Interactively review files for deletion?"; then
  DELETED=0
  while IFS= read -r line; do
    FILE=$(echo "$line" | awk '{print $2}')
    SIZE=$(echo "$line" | awk '{print $1}')
    echo -e "\n  ${BOLD}$FILE${RESET}  ${DIM}($SIZE)${RESET}"
    if confirm "  Delete this file?"; then
      rm -f "$FILE"
      log_success "  Deleted: $FILE"
      (( DELETED++ ))
    fi
  done < "$TMPFILE"
  log_success "Deleted $DELETED file(s)."
fi

rm -f "$TMPFILE"
