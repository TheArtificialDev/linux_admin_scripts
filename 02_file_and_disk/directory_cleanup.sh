#!/usr/bin/env bash
# =============================================================================
# directory_cleanup.sh — Clean temp dirs, old logs, and cache with confirmation
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Directory Cleanup"

FREED=0

cleanup_dir() {
  local label="$1" path="$2" pattern="${3:-*}" age="${4:-0}"
  if [[ ! -d "$path" ]]; then log_warn "$label: $path not found — skipped."; return; fi

  if [[ "$age" -gt 0 ]]; then
    SIZE=$(find "$path" -name "$pattern" -mtime +"$age" -exec du -sb {} + 2>/dev/null | awk '{s+=$1} END{print s+0}')
    COUNT=$(find "$path" -name "$pattern" -mtime +"$age" 2>/dev/null | wc -l)
  else
    SIZE=$(du -sb "$path" 2>/dev/null | awk '{print $1}')
    COUNT=$(find "$path" -name "$pattern" 2>/dev/null | wc -l)
  fi

  SIZE_HR=$(numfmt --to=iec "$SIZE" 2>/dev/null || echo "${SIZE}B")
  echo -e "  ${BOLD}$label${RESET}  ${DIM}($path, $COUNT files, ~$SIZE_HR)${RESET}"
}

log_step "Analyzing targets..."
cleanup_dir "/tmp files older than 7d" "/tmp" "*" "7"
cleanup_dir "/var/tmp files older than 30d" "/var/tmp" "*" "30"
cleanup_dir "Old log files (*.gz)" "/var/log" "*.gz" "0"
cleanup_dir "Journal logs" "/var/log/journal" "*" "0"
cleanup_dir "APT cache" "/var/cache/apt/archives" "*.deb" "0"
cleanup_dir "DNF cache" "/var/cache/dnf" "*" "0"
cleanup_dir "Thumbnail cache" "/root/.cache/thumbnails" "*" "0"
cleanup_dir "Old core dumps" "/var/lib/systemd/coredump" "*" "0"
separator

TARGETS=(
  "Clean /tmp (files older than 7 days)"
  "Clean /var/tmp (files older than 30 days)"
  "Remove compressed log archives (/var/log/*.gz)"
  "Vacuum systemd journal (keep last 2 weeks)"
  "Clean APT package cache"
  "Clean DNF/YUM cache"
  "Remove old core dumps"
  "Run all of the above"
)

ACTION=$(menu "Select cleanup target" "${TARGETS[@]}")

case "$ACTION" in
  "Clean /tmp (files older than 7 days)")
    find /tmp -mtime +7 -delete 2>/dev/null; log_success "Cleaned /tmp" ;;
  "Clean /var/tmp (files older than 30 days)")
    find /var/tmp -mtime +30 -delete 2>/dev/null; log_success "Cleaned /var/tmp" ;;
  "Remove compressed log archives (/var/log/*.gz)")
    find /var/log -name "*.gz" -delete 2>/dev/null; log_success "Removed compressed logs" ;;
  "Vacuum systemd journal (keep last 2 weeks)")
    journalctl --vacuum-time=2weeks; log_success "Journal vacuumed" ;;
  "Clean APT package cache")
    command -v apt-get &>/dev/null && apt-get clean && log_success "APT cache cleaned" || log_warn "apt-get not found" ;;
  "Clean DNF/YUM cache")
    if command -v dnf &>/dev/null; then dnf clean all; log_success "DNF cache cleaned"
    elif command -v yum &>/dev/null; then yum clean all; log_success "YUM cache cleaned"
    else log_warn "No dnf/yum found"; fi ;;
  "Remove old core dumps")
    find /var/lib/systemd/coredump -type f -delete 2>/dev/null; log_success "Core dumps removed" ;;
  "Run all of the above")
    find /tmp -mtime +7 -delete 2>/dev/null
    find /var/tmp -mtime +30 -delete 2>/dev/null
    find /var/log -name "*.gz" -delete 2>/dev/null
    journalctl --vacuum-time=2weeks 2>/dev/null || true
    command -v apt-get &>/dev/null && apt-get clean 2>/dev/null || true
    command -v dnf &>/dev/null && dnf clean all 2>/dev/null || true
    find /var/lib/systemd/coredump -type f -delete 2>/dev/null || true
    log_success "All cleanup targets processed." ;;
  exit) log_info "Aborted."; exit 0 ;;
esac

log_success "Cleanup complete."
