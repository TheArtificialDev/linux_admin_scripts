#!/usr/bin/env bash
# =============================================================================
# remote_sync.sh — Sync directories to a remote host over SSH/rsync
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

check_deps rsync ssh

log_header "Remote Sync"

ACTION=$(menu "Remote Sync" \
  "Sync local directory to remote host" \
  "Sync remote host to local directory" \
  "Mirror (bidirectional)" \
  "Continuous sync (watch mode)")

do_rsync() {
  local src="$1" dst="$2" extra="${3:-}"
  rsync -avz --progress --delete \
    -e "ssh -o StrictHostKeyChecking=accept-new" \
    $extra "$src" "$dst" 2>&1
}

case "$ACTION" in
  "Sync local directory to remote host")
    LOCAL_DIR=$(prompt_input "Local directory")
    REMOTE_USER=$(prompt_input "Remote user" "$(whoami)")
    REMOTE_HOST=$(prompt_input "Remote host")
    REMOTE_PATH=$(prompt_input "Remote destination path")
    EXCLUDE=$(prompt_input "Exclude pattern (leave blank)" "")
    EXTRA=""
    [[ -n "$EXCLUDE" ]] && EXTRA="--exclude=$EXCLUDE"
    log_step "Syncing $LOCAL_DIR → ${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}"
    do_rsync "${LOCAL_DIR}/" "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/" "$EXTRA"
    log_success "Sync complete." ;;

  "Sync remote host to local directory")
    REMOTE_USER=$(prompt_input "Remote user")
    REMOTE_HOST=$(prompt_input "Remote host")
    REMOTE_PATH=$(prompt_input "Remote source path")
    LOCAL_DIR=$(prompt_input "Local destination directory")
    mkdir -p "$LOCAL_DIR"
    log_step "Syncing ${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH} → $LOCAL_DIR"
    do_rsync "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/" "${LOCAL_DIR}/"
    log_success "Sync complete." ;;

  "Mirror (bidirectional)")
    log_warn "True bidirectional sync requires conflict resolution. This will do sequential sync."
    LOCAL_DIR=$(prompt_input "Local directory")
    REMOTE_USER=$(prompt_input "Remote user")
    REMOTE_HOST=$(prompt_input "Remote host")
    REMOTE_PATH=$(prompt_input "Remote path")
    log_step "Phase 1: Local → Remote"
    do_rsync "${LOCAL_DIR}/" "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/"
    log_step "Phase 2: Remote → Local"
    do_rsync "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/" "${LOCAL_DIR}/"
    log_success "Mirror sync complete." ;;

  "Continuous sync (watch mode)")
    check_deps inotifywait
    LOCAL_DIR=$(prompt_input "Local directory to watch")
    REMOTE_USER=$(prompt_input "Remote user")
    REMOTE_HOST=$(prompt_input "Remote host")
    REMOTE_PATH=$(prompt_input "Remote path")
    log_info "Watching $LOCAL_DIR for changes — press Ctrl+C to stop."
    while inotifywait -r -e modify,create,delete,move "$LOCAL_DIR" 2>/dev/null; do
      log_info "Change detected — syncing..."
      rsync -az --delete -e "ssh" "${LOCAL_DIR}/" "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/" \
        && log_success "Synced at $(date '+%H:%M:%S')"
    done ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
