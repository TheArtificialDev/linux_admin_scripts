#!/usr/bin/env bash
# =============================================================================
# file_integrity_monitor.sh — Setup AIDE and run integrity checks
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "File Integrity Monitor (AIDE)"

ACTION=$(menu "File Integrity Monitor" \
  "Install and initialize AIDE" \
  "Run integrity check" \
  "View last check report" \
  "Update AIDE database (after changes)" \
  "Add custom watch path" \
  "Schedule daily checks (cron)")

AIDE_DB="/var/lib/aide/aide.db"
AIDE_CONF="/etc/aide/aide.conf"
REPORT_DIR="/var/log/aide"

case "$ACTION" in
  "Install and initialize AIDE")
    detect_distro
    [[ "$PKG_MGR" == "apt" ]] && apt-get install -y aide aide-common || $PKG_INSTALL aide
    log_step "Initializing AIDE database (this may take several minutes)..."
    spinner_start "Building baseline..."
    aideinit 2>/dev/null || aide --init 2>/dev/null
    spinner_stop
    # Move new db into place
    [[ -f /var/lib/aide/aide.db.new ]] && cp /var/lib/aide/aide.db.new "$AIDE_DB"
    log_success "AIDE initialized. Database: $AIDE_DB" ;;

  "Run integrity check")
    [[ ! -f "$AIDE_DB" ]] && { log_error "AIDE database not found. Initialize first."; exit 1; }
    mkdir -p "$REPORT_DIR"
    REPORT="$REPORT_DIR/aide_check_$(date +%Y%m%d_%H%M%S).txt"
    log_step "Running integrity check..."
    spinner_start "Checking..."
    aide --check 2>&1 | tee "$REPORT"
    RC=${PIPESTATUS[0]}
    spinner_stop

    CHANGED=$(grep -c "^f" "$REPORT" 2>/dev/null || echo 0)
    ADDED=$(grep -c "^a" "$REPORT" 2>/dev/null || echo 0)
    REMOVED=$(grep -c "^r" "$REPORT" 2>/dev/null || echo 0)

    separator
    echo -e "  ${YELLOW}Changed files${RESET} : $CHANGED"
    echo -e "  ${GREEN}Added files${RESET}   : $ADDED"
    echo -e "  ${RED}Removed files${RESET} : $REMOVED"
    log_info "Full report: $REPORT"
    [[ "$RC" -eq 0 ]] && log_success "Integrity check passed — no changes." || \
      log_warn "Changes detected! Review the report." ;;

  "View last check report")
    LAST=$(ls -t "$REPORT_DIR"/aide_check_*.txt 2>/dev/null | head -1)
    [[ -z "$LAST" ]] && { log_warn "No reports found."; exit 0; }
    less "$LAST" ;;

  "Update AIDE database (after changes)")
    log_warn "This will accept all current changes as the new baseline."
    confirm "Update AIDE database?" "n" || exit 0
    aide --update 2>/dev/null
    cp /var/lib/aide/aide.db.new "$AIDE_DB" 2>/dev/null || true
    log_success "AIDE database updated." ;;

  "Add custom watch path")
    WATCH_PATH=$(prompt_input "Path to monitor (e.g. /etc/myapp)")
    RULE_NAME=$(prompt_input "Rule name" "NORMAL")
    backup_file "$AIDE_CONF"
    echo "${WATCH_PATH}  ${RULE_NAME}" >> "$AIDE_CONF"
    log_success "Watch path added to AIDE config."
    log_info "Re-initialize or update the database to apply changes." ;;

  "Schedule daily checks (cron)")
    CRON_ENTRY="0 2 * * * root aide --check > /var/log/aide/daily_\$(date +\%Y\%m\%d).txt 2>&1"
    if grep -q "aide --check" /etc/crontab 2>/dev/null; then
      log_warn "AIDE cron job already exists."
    else
      echo "$CRON_ENTRY" >> /etc/crontab
      log_success "Daily AIDE check scheduled at 02:00."
    fi ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
