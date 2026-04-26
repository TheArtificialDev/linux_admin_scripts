#!/usr/bin/env bash
# =============================================================================
# rootkit_scanner.sh — Run rkhunter/chkrootkit and show summary report
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Rootkit Scanner"

REPORT="/tmp/rootkit_scan_$(date +%Y%m%d_%H%M%S).txt"

install_tool() {
  local tool="$1"
  if ! command -v "$tool" &>/dev/null; then
    log_info "Installing $tool..."
    detect_distro
    [[ "$PKG_MGR" == "apt" ]] && apt-get install -y "$tool" || $PKG_INSTALL "$tool"
  fi
}

ACTION=$(menu "Rootkit Scanner" \
  "Run rkhunter scan" \
  "Run chkrootkit scan" \
  "Run both" \
  "Update rkhunter database" \
  "View last scan report")

run_rkhunter() {
  install_tool rkhunter
  log_step "Running rkhunter..."
  spinner_start "Scanning..."
  rkhunter --check --sk --nocolors 2>&1 | tee "$REPORT"
  spinner_stop
  # Summary
  WARNINGS=$(grep -c "Warning:" "$REPORT" 2>/dev/null || echo 0)
  FOUND=$(grep -c "Found:" "$REPORT" 2>/dev/null || echo 0)
  separator
  echo -e "  ${YELLOW}Warnings${RESET}: $WARNINGS"
  echo -e "  ${RED}Found   ${RESET}: $FOUND"
  log_info "Full report: $REPORT"
}

run_chkrootkit() {
  install_tool chkrootkit
  log_step "Running chkrootkit..."
  spinner_start "Scanning..."
  chkrootkit 2>&1 | tee -a "$REPORT"
  spinner_stop
  INFECTED=$(grep -c "INFECTED" "$REPORT" 2>/dev/null || echo 0)
  separator
  if [[ "$INFECTED" -gt 0 ]]; then
    log_error "chkrootkit found $INFECTED potential infection(s)!"
    grep "INFECTED" "$REPORT" | sed 's/^/  /'
  else
    log_success "chkrootkit: no infections found."
  fi
}

case "$ACTION" in
  "Run rkhunter scan")     run_rkhunter ;;
  "Run chkrootkit scan")   run_chkrootkit ;;
  "Run both")              run_rkhunter; separator; run_chkrootkit ;;
  "Update rkhunter database")
    install_tool rkhunter
    rkhunter --update
    log_success "rkhunter database updated." ;;
  "View last scan report")
    LAST=$(ls -t /tmp/rootkit_scan_*.txt 2>/dev/null | head -1)
    [[ -z "$LAST" ]] && { log_warn "No scan reports found."; exit 0; }
    less "$LAST" ;;
  exit) log_info "Aborted."; exit 0 ;;
esac
