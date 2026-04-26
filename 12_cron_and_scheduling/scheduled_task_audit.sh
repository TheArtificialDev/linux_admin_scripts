#!/usr/bin/env bash
# =============================================================================
# scheduled_task_audit.sh — Audit all scheduled tasks across cron/at/systemd
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Scheduled Task Audit"

REPORT="/tmp/scheduled_tasks_$(date +%Y%m%d_%H%M%S).txt"

{
echo "Scheduled Task Audit — $(date)"
echo "Host: $(hostname)"
echo ""

log_step "System crontab (/etc/crontab)"
[[ -f /etc/crontab ]] && grep -v "^#\|^$" /etc/crontab | sed 's/^/  /' || echo "  (empty)"

log_step "cron.d directory (/etc/cron.d/)"
for f in /etc/cron.d/*; do
  [[ -f "$f" ]] && {
    echo -e "\n  ${BOLD}$(basename "$f"):${RESET}"
    grep -v "^#\|^$" "$f" | sed 's/^/    /'
  }
done

log_step "User crontabs"
if [[ -d /var/spool/cron/crontabs ]]; then
  for tab in /var/spool/cron/crontabs/*; do
    [[ -f "$tab" ]] && {
      echo -e "\n  ${BOLD}$(basename "$tab"):${RESET}"
      cat "$tab" | grep -v "^#\|^$" | sed 's/^/    /'
    }
  done
elif [[ -d /var/spool/cron ]]; then
  for tab in /var/spool/cron/*; do
    [[ -f "$tab" ]] && {
      echo -e "\n  ${BOLD}$(basename "$tab"):${RESET}"
      cat "$tab" | grep -v "^#\|^$" | sed 's/^/    /'
    }
  done
fi

log_step "Systemd timers"
systemctl list-timers --all --no-pager 2>/dev/null | head -40 | sed 's/^/  /'

log_step "Anacron jobs"
[[ -f /etc/anacrontab ]] && grep -v "^#\|^$" /etc/anacrontab | sed 's/^/  /'

log_step "at queue"
atq 2>/dev/null | sed 's/^/  /' || echo "  (empty)"

log_step "cron periodic directories"
for d in /etc/cron.hourly /etc/cron.daily /etc/cron.weekly /etc/cron.monthly; do
  [[ -d "$d" ]] && {
    echo -e "\n  ${BOLD}$d/${RESET}"
    ls "$d" 2>/dev/null | sed 's/^/    /'
  }
done

} | tee "$REPORT"

log_success "Audit saved: $REPORT"
