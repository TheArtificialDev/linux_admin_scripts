#!/usr/bin/env bash
# =============================================================================
# restore_from_backup.sh — Interactive restore with integrity check
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Restore from Backup"

BACKUP_DIR=$(prompt_input "Directory containing backups" "/backup")

log_step "Available backups in $BACKUP_DIR"
ls -lh "$BACKUP_DIR" 2>/dev/null | grep -E "\.tar|\.gz|\.bz2|\.xz|\.pgdump|\.sql" | \
  awk '{printf "  %-40s %s\n", $9, $5}' | nl

BACKUP_FILE=$(prompt_input "Backup file to restore (full path or filename in $BACKUP_DIR)")
[[ "${BACKUP_FILE:0:1}" != "/" ]] && BACKUP_FILE="$BACKUP_DIR/$BACKUP_FILE"
[[ ! -f "$BACKUP_FILE" ]] && { log_error "File not found: $BACKUP_FILE"; exit 1; }

log_info "File   : $BACKUP_FILE"
log_info "Size   : $(du -sh "$BACKUP_FILE" | cut -f1)"

# Verify checksum if available
CHECKSUM_FILE="${BACKUP_FILE}.sha256"
if [[ -f "$CHECKSUM_FILE" ]]; then
  log_step "Verifying integrity..."
  if sha256sum -c "$CHECKSUM_FILE" 2>/dev/null; then
    log_success "Integrity check passed."
  else
    log_error "Integrity check FAILED. Backup may be corrupted."
    confirm "Proceed anyway?" "n" || exit 1
  fi
else
  log_warn "No checksum file found — skipping integrity verification."
fi

RESTORE_TYPE=$(menu "Restore type" \
  "tar archive (filesystem)" \
  "MySQL database (.sql.gz)" \
  "PostgreSQL database (.pgdump)" \
  "MongoDB dump (.tar.gz)")

case "$RESTORE_TYPE" in
  "tar archive (filesystem)")
    RESTORE_TO=$(prompt_input "Restore to directory (/ for full restore)" "/restore_staging")
    log_warn "This will OVERWRITE files at $RESTORE_TO."
    confirm "Proceed with restore?" "n" || exit 0
    mkdir -p "$RESTORE_TO"
    spinner_start "Restoring..."
    tar -xaf "$BACKUP_FILE" -C "$RESTORE_TO" 2>/dev/null
    spinner_stop
    log_success "Restored to $RESTORE_TO" ;;

  "MySQL database (.sql.gz)")
    check_deps mysql
    DB_NAME=$(prompt_input "Target database name")
    HOST=$(prompt_input "MySQL host" "localhost")
    USER=$(prompt_input "MySQL user" "root")
    PASS=$(prompt_secret "MySQL password")
    PASS_ARG="-p${PASS}"
    mysql -h "$HOST" -u "$USER" ${PASS_ARG} -e "CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\`;" 2>/dev/null
    spinner_start "Restoring..."
    zcat "$BACKUP_FILE" | mysql -h "$HOST" -u "$USER" ${PASS_ARG} "$DB_NAME" 2>/dev/null
    spinner_stop
    log_success "MySQL database '$DB_NAME' restored." ;;

  "PostgreSQL database (.pgdump)")
    check_deps pg_restore
    DB_NAME=$(prompt_input "Target database name")
    PG_USER=$(prompt_input "PostgreSQL user" "postgres")
    sudo -u "$PG_USER" createdb "$DB_NAME" 2>/dev/null || true
    spinner_start "Restoring..."
    sudo -u "$PG_USER" pg_restore -d "$DB_NAME" -Fc "$BACKUP_FILE" 2>/dev/null
    spinner_stop
    log_success "PostgreSQL database '$DB_NAME' restored." ;;

  "MongoDB dump (.tar.gz)")
    check_deps mongorestore
    EXTRACT_DIR="/tmp/mongo_restore_$$"
    mkdir -p "$EXTRACT_DIR"
    tar -xzf "$BACKUP_FILE" -C "$EXTRACT_DIR"
    DUMP_DIR=$(find "$EXTRACT_DIR" -maxdepth 1 -type d | tail -1)
    URI=$(prompt_input "MongoDB URI" "mongodb://localhost:27017")
    spinner_start "Restoring..."
    mongorestore --uri="$URI" "$DUMP_DIR" 2>/dev/null
    spinner_stop
    rm -rf "$EXTRACT_DIR"
    log_success "MongoDB restored." ;;

  exit) exit 0 ;;
esac
