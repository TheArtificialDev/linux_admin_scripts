#!/usr/bin/env bash
# =============================================================================
# full_backup.sh — Full system backup using tar with compression and checksum
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Full System Backup"

BACKUP_DIR=$(prompt_input "Backup destination directory" "/backup")
HOSTNAME_CLEAN=$(hostname | tr '.' '_')
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
ARCHIVE="${BACKUP_DIR}/${HOSTNAME_CLEAN}_full_${TIMESTAMP}.tar.gz"
CHECKSUM="${ARCHIVE}.sha256"

EXCLUDE_DIRS=("/proc" "/sys" "/dev" "/run" "/tmp" "/mnt" "/media" "/lost+found" "$BACKUP_DIR")
SOURCE=$(prompt_input "Source to backup" "/")
COMPRESSION=$(menu "Compression" "gzip (.tar.gz)" "bzip2 (.tar.bz2)" "xz (.tar.xz)" "none (.tar)")

case "$COMPRESSION" in
  "gzip (.tar.gz)")  EXT=".tar.gz";  COMPRESS="-z" ;;
  "bzip2 (.tar.bz2)") EXT=".tar.bz2"; COMPRESS="-j"; ARCHIVE="${BACKUP_DIR}/${HOSTNAME_CLEAN}_full_${TIMESTAMP}.tar.bz2" ;;
  "xz (.tar.xz)")    EXT=".tar.xz";  COMPRESS="-J"; ARCHIVE="${BACKUP_DIR}/${HOSTNAME_CLEAN}_full_${TIMESTAMP}.tar.xz" ;;
  "none (.tar)")     EXT=".tar";     COMPRESS="";   ARCHIVE="${BACKUP_DIR}/${HOSTNAME_CLEAN}_full_${TIMESTAMP}.tar" ;;
  exit) exit 0 ;;
esac

mkdir -p "$BACKUP_DIR"

# Build exclude args
EXCLUDE_ARGS=()
for dir in "${EXCLUDE_DIRS[@]}"; do
  EXCLUDE_ARGS+=("--exclude=$dir")
done
EXCLUDE_ARGS+=("--exclude=$ARCHIVE")

# Get estimated size
log_info "Estimating backup size..."
spinner_start "Calculating..."
EST_SIZE=$(df -BM "$SOURCE" --output=used 2>/dev/null | tail -1 | tr -d 'M' || echo "?")
spinner_stop
log_info "Estimated backup size: ~${EST_SIZE}MB"

confirm "Create full backup to $ARCHIVE?" "y" || exit 0

START=$(date +%s)
log_step "Creating backup..."

tar "${COMPRESS}" -cpf "$ARCHIVE" "${EXCLUDE_ARGS[@]}" --one-file-system "$SOURCE" 2>/dev/null || {
  log_error "tar exited with error. Some files may be missing."
}

END=$(date +%s)
ELAPSED=$(( END - START ))
ARCHIVE_SIZE=$(du -sh "$ARCHIVE" 2>/dev/null | cut -f1)

log_step "Generating checksum..."
sha256sum "$ARCHIVE" > "$CHECKSUM"
log_success "Checksum: $CHECKSUM"

separator
echo -e "  Archive : ${BOLD}$ARCHIVE${RESET}"
echo -e "  Size    : ${BOLD}$ARCHIVE_SIZE${RESET}"
echo -e "  Time    : ${BOLD}${ELAPSED}s${RESET}"
echo -e "  SHA256  : ${DIM}$(cut -d' ' -f1 "$CHECKSUM")${RESET}"

log_success "Backup complete."
