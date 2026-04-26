#!/usr/bin/env bash
# =============================================================================
# incremental_backup.sh — rsync-based incremental backup with rotation
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
check_deps rsync

log_header "Incremental Backup (rsync)"

SOURCE=$(prompt_input "Source directory" "/home")
DEST=$(prompt_input "Backup destination" "/backup/incremental")
KEEP_DAYS=$(prompt_input "Keep backups for N days" "30")
EXCLUDE_FILE=$(prompt_input "Exclude file path (leave blank to skip)" "")

TIMESTAMP=$(date +%Y%m%d_%H%M%S)
CURRENT="${DEST}/current"
BACKUP_PATH="${DEST}/backup_${TIMESTAMP}"

mkdir -p "$DEST"

# Find last backup for --link-dest (hard links for unchanged files)
LAST_BACKUP=$(ls -td "${DEST}"/backup_* 2>/dev/null | head -1)

# Build rsync options
RSYNC_OPTS=(-avz --delete --human-readable --stats)
[[ -n "$LAST_BACKUP" ]] && RSYNC_OPTS+=(--link-dest="$LAST_BACKUP")
[[ -n "$EXCLUDE_FILE" && -f "$EXCLUDE_FILE" ]] && RSYNC_OPTS+=(--exclude-from="$EXCLUDE_FILE")

log_step "Starting incremental backup..."
log_info "Source : $SOURCE"
log_info "Target : $BACKUP_PATH"
[[ -n "$LAST_BACKUP" ]] && log_info "Linking to: $LAST_BACKUP"

START=$(date +%s)
mkdir -p "$BACKUP_PATH"

rsync "${RSYNC_OPTS[@]}" "${SOURCE}/" "${BACKUP_PATH}/" 2>&1 | tee "/tmp/rsync_log_${TIMESTAMP}.txt"

END=$(date +%s)
log_success "Backup complete in $(( END - START ))s."

# Update 'current' symlink
ln -sfn "$BACKUP_PATH" "$CURRENT"
log_success "Updated 'current' symlink: $CURRENT"

# Rotate old backups
log_step "Rotating backups older than $KEEP_DAYS days..."
REMOVED=0
find "$DEST" -maxdepth 1 -name "backup_*" -type d -mtime +"$KEEP_DAYS" | while read -r old; do
  log_info "Removing old backup: $old"
  rm -rf "$old"
  (( REMOVED++ )) || true
done
log_success "Rotation complete."

# Stats
separator
TOTAL_SIZE=$(du -sh "$DEST" 2>/dev/null | cut -f1)
COUNT=$(ls -d "${DEST}"/backup_* 2>/dev/null | wc -l)
echo -e "  Total backups : $COUNT"
echo -e "  Total size    : $TOTAL_SIZE"
