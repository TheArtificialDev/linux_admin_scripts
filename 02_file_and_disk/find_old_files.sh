#!/usr/bin/env bash
# =============================================================================
# find_old_files.sh — Locate files older than N days; archive or delete
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Find Old Files"

SEARCH_PATH=$(prompt_input "Search path" "/var/log")
DAYS=$(prompt_input "Files older than (days)" "30")
PATTERN=$(prompt_input "File pattern (e.g. *.log, leave blank for all)" "*")

ACTION=$(menu "Action for found files" "List only" "Archive to tarball" "Delete" "Move to directory")

log_step "Searching for files older than $DAYS days matching '$PATTERN' in $SEARCH_PATH..."
spinner_start "Scanning..."

TMPFILE=$(mktemp)
find "$SEARCH_PATH" -xdev -type f -name "$PATTERN" -mtime +"$DAYS" 2>/dev/null > "$TMPFILE"
spinner_stop

COUNT=$(wc -l < "$TMPFILE")
if [[ "$COUNT" -eq 0 ]]; then
  log_info "No matching files found."
  rm -f "$TMPFILE"
  exit 0
fi
log_success "Found $COUNT file(s)."

case "$ACTION" in
  "List only")
    xargs -a "$TMPFILE" ls -lh 2>/dev/null || cat "$TMPFILE"
    ;;

  "Archive to tarball")
    ARCHIVE=$(prompt_input "Archive path" "/tmp/old_files_$(date +%Y%m%d).tar.gz")
    spinner_start "Creating archive..."
    tar -czf "$ARCHIVE" -T "$TMPFILE" 2>/dev/null
    spinner_stop
    log_success "Archived $COUNT files to $ARCHIVE ($(du -sh "$ARCHIVE" | cut -f1))."
    if confirm "Delete original files after archiving?"; then
      xargs -a "$TMPFILE" rm -f
      log_success "Original files deleted."
    fi
    ;;

  "Delete")
    echo -e "${RED}${BOLD}This will permanently delete $COUNT files.${RESET}"
    confirm "Proceed?" "n" || exit 0
    xargs -a "$TMPFILE" rm -f
    log_success "Deleted $COUNT files."
    ;;

  "Move to directory")
    DEST=$(prompt_input "Destination directory" "/tmp/old_files_archive")
    mkdir -p "$DEST"
    while IFS= read -r f; do
      mv "$f" "$DEST/" 2>/dev/null && log_info "Moved: $f" || log_warn "Could not move: $f"
    done < "$TMPFILE"
    log_success "Files moved to $DEST."
    ;;

  exit) log_info "Aborted."; exit 0 ;;
esac

rm -f "$TMPFILE"
