#!/usr/bin/env bash
# =============================================================================
# cron_manager.sh — Add, remove, list, and test cron jobs for any user
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Cron Job Manager"

ACTION=$(menu "Cron Manager" \
  "List cron jobs (current user)" \
  "List all system cron jobs" \
  "Add cron job" \
  "Remove cron job" \
  "Test a cron expression" \
  "Schedule a one-time job (at)" \
  "Show system cron directories")

case "$ACTION" in
  "List cron jobs (current user)")
    log_step "Cron jobs for $(whoami)"
    crontab -l 2>/dev/null | nl | sed 's/^/  /' || log_info "No cron jobs for $(whoami)." ;;

  "List all system cron jobs")
    log_step "System crontabs"
    for f in /etc/crontab /etc/cron.d/*; do
      [[ -f "$f" ]] && echo -e "\n${BOLD}$f:${RESET}" && grep -v "^#\|^$" "$f" | sed 's/^/  /'
    done
    log_step "User crontabs"
    for user_dir in /var/spool/cron/crontabs/* /var/spool/cron/*; do
      [[ -f "$user_dir" ]] && {
        echo -e "\n${BOLD}$(basename "$user_dir"):${RESET}"
        cat "$user_dir" | grep -v "^#\|^$" | sed 's/^/  /'
      }
    done 2>/dev/null ;;

  "Add cron job")
    TARGET_USER=$(prompt_input "User to add cron job for" "$(whoami)")
    log_info "Cron format: minute hour day month weekday command"
    PRESET=$(menu "Schedule preset" \
      "Custom" "Every minute" "Every hour" "Daily at midnight" \
      "Daily at specific time" "Weekly (Sunday)" "Monthly (1st)")
    case "$PRESET" in
      "Every minute")  SCHEDULE="* * * * *" ;;
      "Every hour")    SCHEDULE="0 * * * *" ;;
      "Daily at midnight") SCHEDULE="0 0 * * *" ;;
      "Daily at specific time")
        HOUR=$(prompt_input "Hour (0-23)" "2")
        MIN=$(prompt_input "Minute (0-59)" "0")
        SCHEDULE="${MIN} ${HOUR} * * *" ;;
      "Weekly (Sunday)") SCHEDULE="0 0 * * 0" ;;
      "Monthly (1st)") SCHEDULE="0 0 1 * *" ;;
      "Custom")
        SCHEDULE=$(prompt_input "Cron schedule (e.g. '0 2 * * 1')")
        ;;
      exit) exit 0 ;;
    esac
    COMMAND=$(prompt_input "Command to run")
    LOG_OUTPUT=$(prompt_input "Redirect output to (leave blank for none)" "")
    [[ -n "$LOG_OUTPUT" ]] && COMMAND="$COMMAND >> $LOG_OUTPUT 2>&1"
    CRON_LINE="$SCHEDULE $COMMAND"
    log_info "Adding: $CRON_LINE"
    if [[ "$TARGET_USER" == "$(whoami)" ]]; then
      (crontab -l 2>/dev/null; echo "$CRON_LINE") | crontab -
    else
      require_root
      (crontab -u "$TARGET_USER" -l 2>/dev/null; echo "$CRON_LINE") | crontab -u "$TARGET_USER" -
    fi
    log_success "Cron job added for $TARGET_USER." ;;

  "Remove cron job")
    TARGET_USER=$(prompt_input "User" "$(whoami)")
    crontab -u "$TARGET_USER" -l 2>/dev/null | nl
    LINE=$(prompt_input "Line number to remove")
    CURRENT=$(crontab -u "$TARGET_USER" -l 2>/dev/null)
    TOTAL=$(echo "$CURRENT" | wc -l)
    echo "$CURRENT" | sed -n "${LINE}p" | sed 's/^/  Removing: /'
    confirm "Remove this cron job?" "y" || exit 0
    echo "$CURRENT" | sed "${LINE}d" | crontab -u "$TARGET_USER" -
    log_success "Cron job removed." ;;

  "Test a cron expression")
    log_info "This will show when a cron expression next runs."
    if command -v cronplan &>/dev/null; then
      EXPR=$(prompt_input "Cron expression (min hour dom mon dow)")
      cronplan "$EXPR" | head -10
    elif python3 -c "import croniter" 2>/dev/null; then
      EXPR=$(prompt_input "Cron expression")
      python3 - <<PYEOF
from croniter import croniter
from datetime import datetime
c = croniter("$EXPR", datetime.now())
print("Next 5 runs:")
for _ in range(5):
    print("  ", c.get_next(datetime))
PYEOF
    else
      log_warn "Install 'cronplan' or 'python3-croniter' for cron expression testing."
    fi ;;

  "Schedule a one-time job (at)")
    check_deps at
    WHEN=$(prompt_input "When to run (e.g. 'now + 5 minutes', '14:00', 'midnight')")
    COMMAND=$(prompt_input "Command to run")
    echo "$COMMAND" | at "$WHEN" 2>&1
    log_success "Job scheduled: $COMMAND at $WHEN"
    atq ;;

  "Show system cron directories")
    for d in /etc/cron.hourly /etc/cron.daily /etc/cron.weekly /etc/cron.monthly; do
      [[ -d "$d" ]] && echo -e "\n  ${BOLD}$d/${RESET}" && ls "$d" | sed 's/^/    /'
    done ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
