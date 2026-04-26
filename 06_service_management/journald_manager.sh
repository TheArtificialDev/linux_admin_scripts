#!/usr/bin/env bash
# =============================================================================
# journald_manager.sh — Configure journald retention and vacuum old logs
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
JOURNALD_CONF="/etc/systemd/journald.conf"

log_header "journald Manager"

log_step "Current journal status"
journalctl --disk-usage 2>/dev/null

ACTION=$(menu "journald Manager" \
  "Show journal size and disk usage" \
  "Vacuum by size" \
  "Vacuum by time" \
  "Configure retention limits" \
  "Search journal logs" \
  "Export journal to file" \
  "Rotate journal now")

case "$ACTION" in
  "Show journal size and disk usage")
    journalctl --disk-usage
    ls -lh /var/log/journal/ 2>/dev/null || ls -lh /run/log/journal/ 2>/dev/null ;;

  "Vacuum by size")
    MAX_SIZE=$(prompt_input "Keep total journal size under (e.g. 500M, 1G)" "500M")
    journalctl --vacuum-size="$MAX_SIZE"
    log_success "Journal vacuumed to $MAX_SIZE"
    journalctl --disk-usage ;;

  "Vacuum by time")
    MAX_TIME=$(prompt_input "Remove journals older than (e.g. 2weeks, 30days)" "2weeks")
    journalctl --vacuum-time="$MAX_TIME"
    log_success "Journal entries older than $MAX_TIME removed."
    journalctl --disk-usage ;;

  "Configure retention limits")
    backup_file "$JOURNALD_CONF"
    log_step "Current configuration"
    grep -v "^#\|^$" "$JOURNALD_CONF" 2>/dev/null | sed 's/^/  /'

    SYS_MAX=$(prompt_input "SystemMaxUse (e.g. 1G, empty to skip)" "")
    SYS_KEEP=$(prompt_input "SystemKeepFree (e.g. 500M, empty to skip)" "")
    MAX_FILE=$(prompt_input "SystemMaxFileSize (e.g. 50M, empty to skip)" "")
    MAX_RTENT=$(prompt_input "MaxRetentionSec (e.g. 1month, empty to skip)" "")
    COMPRESS=$(prompt_input "Compress [yes/no]" "yes")
    RATE_LIMIT=$(prompt_input "RateLimitIntervalSec (e.g. 30s)" "30s")
    RATE_BURST=$(prompt_input "RateLimitBurst (messages per interval)" "1000")

    {
      echo "[Journal]"
      [[ -n "$SYS_MAX" ]]    && echo "SystemMaxUse=${SYS_MAX}"
      [[ -n "$SYS_KEEP" ]]   && echo "SystemKeepFree=${SYS_KEEP}"
      [[ -n "$MAX_FILE" ]]   && echo "SystemMaxFileSize=${MAX_FILE}"
      [[ -n "$MAX_RTENT" ]]  && echo "MaxRetentionSec=${MAX_RTENT}"
      echo "Compress=${COMPRESS}"
      echo "RateLimitIntervalSec=${RATE_LIMIT}"
      echo "RateLimitBurst=${RATE_BURST}"
    } >> "$JOURNALD_CONF"

    systemctl restart systemd-journald
    log_success "journald configuration updated and restarted." ;;

  "Search journal logs")
    QUERY=$(prompt_input "Search string")
    UNIT=$(prompt_input "Filter by unit (leave blank for all)" "")
    SINCE=$(prompt_input "Since (e.g. yesterday, '2024-01-01')" "")
    ARGS=("-g" "$QUERY")
    [[ -n "$UNIT" ]] && ARGS+=("-u" "$UNIT")
    [[ -n "$SINCE" ]] && ARGS+=("--since" "$SINCE")
    journalctl "${ARGS[@]}" --no-pager | less ;;

  "Export journal to file")
    OUTPUT=$(prompt_input "Output file path" "/tmp/journal_$(date +%Y%m%d).txt")
    SINCE=$(prompt_input "Since (e.g. yesterday, '2024-01-01', leave blank for all)" "")
    ARGS=()
    [[ -n "$SINCE" ]] && ARGS+=("--since" "$SINCE")
    journalctl "${ARGS[@]}" --no-pager > "$OUTPUT"
    log_success "Journal exported: $OUTPUT ($(du -sh "$OUTPUT" | cut -f1))" ;;

  "Rotate journal now")
    journalctl --rotate
    log_success "Journal rotated." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
