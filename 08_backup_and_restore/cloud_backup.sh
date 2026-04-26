#!/usr/bin/env bash
# =============================================================================
# cloud_backup.sh — Push backups to S3/GCS/Azure Blob with rclone
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Cloud Backup (rclone)"

install_rclone() {
  if ! command -v rclone &>/dev/null; then
    log_info "Installing rclone..."
    curl -fsSL https://rclone.org/install.sh | bash 2>/dev/null
    log_success "rclone installed."
  fi
}

ACTION=$(menu "Cloud Backup" \
  "Configure cloud remote" \
  "Backup directory to cloud" \
  "Sync cloud to local (download)" \
  "List cloud remotes" \
  "List files in cloud remote" \
  "Check rclone status")

case "$ACTION" in
  "Configure cloud remote")
    install_rclone
    log_info "Starting interactive rclone configuration..."
    log_info "Follow the prompts to set up S3, GCS, Azure, or any other provider."
    rclone config ;;

  "Backup directory to cloud")
    install_rclone
    rclone listremotes 2>/dev/null | sed 's/^/  /'
    REMOTE=$(prompt_input "Remote name (e.g. s3remote:, gcs:, azure:)")
    REMOTE_PATH=$(prompt_input "Remote path/bucket (e.g. mybucket/backups)")
    LOCAL_DIR=$(prompt_input "Local directory to backup")
    COMPRESS=$(prompt_input "Compress before upload? [y/n]" "n")
    DELETE_AFTER=$(prompt_input "Delete local files after successful upload? [y/n]" "n")

    [[ ! -d "$LOCAL_DIR" ]] && { log_error "Directory not found: $LOCAL_DIR"; exit 1; }

    RCLONE_ARGS=(--progress --stats 10s)

    if [[ "$COMPRESS" =~ ^[Yy]$ ]]; then
      ARCHIVE="/tmp/cloud_backup_$(date +%Y%m%d_%H%M%S).tar.gz"
      log_info "Compressing to $ARCHIVE..."
      tar -czf "$ARCHIVE" -C "$(dirname "$LOCAL_DIR")" "$(basename "$LOCAL_DIR")"
      rclone copy "$ARCHIVE" "${REMOTE}${REMOTE_PATH}/" "${RCLONE_ARGS[@]}"
      [[ "$DELETE_AFTER" =~ ^[Yy]$ ]] && rm -f "$ARCHIVE"
    else
      rclone sync "$LOCAL_DIR" "${REMOTE}${REMOTE_PATH}" "${RCLONE_ARGS[@]}"
    fi

    log_success "Backup uploaded to ${REMOTE}${REMOTE_PATH}" ;;

  "Sync cloud to local (download)")
    install_rclone
    rclone listremotes 2>/dev/null | sed 's/^/  /'
    REMOTE=$(prompt_input "Remote name (e.g. s3remote:)")
    REMOTE_PATH=$(prompt_input "Remote path")
    LOCAL_DIR=$(prompt_input "Local destination directory")
    mkdir -p "$LOCAL_DIR"
    rclone sync "${REMOTE}${REMOTE_PATH}" "$LOCAL_DIR" --progress
    log_success "Cloud files synced to $LOCAL_DIR" ;;

  "List cloud remotes")
    install_rclone
    rclone listremotes 2>/dev/null | sed 's/^/  /' ;;

  "List files in cloud remote")
    install_rclone
    REMOTE=$(prompt_input "Remote:path to list (e.g. s3remote:mybucket/)")
    rclone lsf "$REMOTE" 2>/dev/null | head -50 | sed 's/^/  /' ;;

  "Check rclone status")
    rclone version 2>/dev/null
    rclone listremotes 2>/dev/null | sed 's/^/  Configured remote: /' ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
