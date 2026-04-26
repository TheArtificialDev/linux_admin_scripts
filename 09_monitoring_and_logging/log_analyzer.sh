#!/usr/bin/env bash
# =============================================================================
# log_analyzer.sh — Parse syslog/auth.log for errors, warnings, and anomalies
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Log Analyzer"

# Find available log
LOGFILE=""
for f in /var/log/syslog /var/log/messages /var/log/auth.log /var/log/secure; do
  [[ -f "$f" ]] && LOGFILE="$f" && break
done

ACTION=$(menu "Log Analyzer" \
  "Analyze syslog/messages for errors" \
  "Analyze auth.log for security events" \
  "Show top error-producing processes" \
  "Find repeated error patterns" \
  "Search logs for pattern" \
  "Show log statistics" \
  "Export filtered log")

analyze_log() {
  local logfile="$1" pattern="$2" label="$3"
  COUNT=$(grep -ci "$pattern" "$logfile" 2>/dev/null || echo 0)
  echo -e "  ${BOLD}$label${RESET}: $COUNT occurrences"
  grep -i "$pattern" "$logfile" 2>/dev/null | tail -5 | sed 's/^/    /'
}

case "$ACTION" in
  "Analyze syslog/messages for errors")
    LOGFILE="${1:-$LOGFILE}"
    [[ -z "$LOGFILE" ]] && { log_error "No syslog found."; exit 1; }
    log_step "Analyzing: $LOGFILE"
    analyze_log "$LOGFILE" "error" "Errors"
    analyze_log "$LOGFILE" "warn" "Warnings"
    analyze_log "$LOGFILE" "crit" "Critical"
    analyze_log "$LOGFILE" "emerg\|panic" "Emergency/Panic"
    analyze_log "$LOGFILE" "oom\|out of memory" "OOM Events"
    analyze_log "$LOGFILE" "segfault" "Segfaults"
    analyze_log "$LOGFILE" "failed" "Failures" ;;

  "Analyze auth.log for security events")
    AUTH_LOG=""
    for f in /var/log/auth.log /var/log/secure; do
      [[ -f "$f" ]] && AUTH_LOG="$f" && break
    done
    [[ -z "$AUTH_LOG" ]] && { log_error "No auth log found."; exit 1; }
    log_step "Auth log: $AUTH_LOG"
    analyze_log "$AUTH_LOG" "Failed password" "Failed SSH logins"
    analyze_log "$AUTH_LOG" "Invalid user" "Invalid usernames"
    analyze_log "$AUTH_LOG" "Accepted publickey" "Successful SSH logins"
    analyze_log "$AUTH_LOG" "sudo:" "Sudo executions"
    analyze_log "$AUTH_LOG" "authentication failure" "PAM auth failures"
    log_step "Top attacking IPs"
    grep "Failed password\|Invalid user" "$AUTH_LOG" 2>/dev/null | \
      grep -oP '\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}' | sort | uniq -c | sort -rn | head -10 | \
      awk '{printf "  %5d  %s\n", $1, $2}' ;;

  "Show top error-producing processes")
    [[ -z "$LOGFILE" ]] && { log_error "No syslog found."; exit 1; }
    log_step "Top error-producing processes"
    grep -i "error\|failed\|critical" "$LOGFILE" 2>/dev/null | \
      grep -oP '[A-Za-z0-9_-]+\[\d+\]' | sort | uniq -c | sort -rn | head -20 | \
      awk '{printf "  %5d  %s\n", $1, $2}' ;;

  "Find repeated error patterns")
    [[ -z "$LOGFILE" ]] && { log_error "No syslog found."; exit 1; }
    HOURS=$(prompt_input "Analyze last N hours" "24")
    log_step "Most common error patterns (last ${HOURS}h)"
    grep -i "error\|failed" "$LOGFILE" 2>/dev/null | \
      awk '{$1=$2=$3=$4=""; print $0}' | sort | uniq -c | sort -rn | head -20 | \
      awk '{printf "  %5d  %s\n", $1, substr($0, index($0,$2))}' ;;

  "Search logs for pattern")
    PATTERN=$(prompt_input "Search pattern (regex)")
    LOG=$(prompt_input "Log file" "${LOGFILE:-/var/log/syslog}")
    SINCE=$(prompt_input "Only from (e.g. yesterday, 2024-01-01, leave blank for all)" "")
    GREP_ARGS="-i"
    if command -v journalctl &>/dev/null && [[ -z "$SINCE" ]]; then
      journalctl -g "$PATTERN" --no-pager | tail -50
    else
      grep $GREP_ARGS "$PATTERN" "$LOG" 2>/dev/null | tail -50 | sed 's/^/  /'
    fi ;;

  "Show log statistics")
    [[ -z "$LOGFILE" ]] && { log_error "No syslog found."; exit 1; }
    log_step "Log file statistics"
    echo -e "  File     : $LOGFILE"
    echo -e "  Size     : $(du -sh "$LOGFILE" | cut -f1)"
    echo -e "  Lines    : $(wc -l < "$LOGFILE")"
    echo -e "  Errors   : $(grep -ci "error" "$LOGFILE" 2>/dev/null || echo 0)"
    echo -e "  Warnings : $(grep -ci "warn" "$LOGFILE" 2>/dev/null || echo 0)"
    echo -e "  First    : $(head -1 "$LOGFILE" | cut -c1-25)"
    echo -e "  Last     : $(tail -1 "$LOGFILE" | cut -c1-25)" ;;

  "Export filtered log")
    LOG=$(prompt_input "Log file" "${LOGFILE:-/var/log/syslog}")
    PATTERN=$(prompt_input "Filter pattern (blank for all)")
    OUT=$(prompt_input "Output file" "/tmp/filtered_log_$(date +%Y%m%d_%H%M%S).txt")
    if [[ -n "$PATTERN" ]]; then
      grep -i "$PATTERN" "$LOG" > "$OUT"
    else
      cp "$LOG" "$OUT"
    fi
    log_success "Exported $(wc -l < "$OUT") lines to $OUT" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
