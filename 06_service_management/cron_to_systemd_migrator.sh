#!/usr/bin/env bash
# =============================================================================
# cron_to_systemd_migrator.sh — Convert cron jobs to systemd timers
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Cron → Systemd Timer Migrator"

log_step "Existing cron jobs (system + current user)"
echo -e "\n${BOLD}System crontabs:${RESET}"
for f in /etc/cron.d/* /etc/crontab; do
  [[ -f "$f" ]] && echo -e "  ${DIM}$f:${RESET}" && grep -v "^#\|^$" "$f" | sed 's/^/    /'
done

echo -e "\n${BOLD}User crontabs:${RESET}"
for user_home in /home/*/; do
  user=$(basename "$user_home")
  crontab -l -u "$user" 2>/dev/null | grep -v "^#\|^$" | while read -r line; do
    echo -e "  ${DIM}$user:${RESET} $line"
  done
done

separator

log_info "Select a cron job line to convert:"
CRON_LINE=$(prompt_input "Paste the cron line (e.g. '0 2 * * * /usr/bin/backup.sh')")
require_var "Cron line" "$CRON_LINE"

# Parse cron schedule and command
MIN=$(echo "$CRON_LINE" | awk '{print $1}')
HOUR=$(echo "$CRON_LINE" | awk '{print $2}')
DOM=$(echo "$CRON_LINE" | awk '{print $3}')
MON=$(echo "$CRON_LINE" | awk '{print $4}')
DOW=$(echo "$CRON_LINE" | awk '{print $5}')
COMMAND=$(echo "$CRON_LINE" | awk '{$1=$2=$3=$4=$5=""; print $0}' | xargs)

# Build OnCalendar from cron schedule
# Simple conversion: daily at specific hour/min
if [[ "$DOM" == "*" && "$MON" == "*" && "$DOW" == "*" ]]; then
  ON_CALENDAR="*-*-* ${HOUR}:${MIN}:00"
elif [[ "$DOW" != "*" ]]; then
  # Day of week based
  DOW_MAP=("Sun" "Mon" "Tue" "Wed" "Thu" "Fri" "Sat")
  DOW_NAME="${DOW_MAP[$DOW]}"
  ON_CALENDAR="${DOW_NAME} ${HOUR}:${MIN}:00"
else
  ON_CALENDAR="${MON}-${DOM} ${HOUR}:${MIN}:00"
fi

log_info "Detected schedule:"
echo -e "  Cron      : ${DIM}$CRON_LINE${RESET}"
echo -e "  OnCalendar: ${BOLD}$ON_CALENDAR${RESET}"
echo -e "  Command   : ${BOLD}$COMMAND${RESET}"

UNIT_NAME=$(prompt_input "Timer unit name (no extension)")
DESCRIPTION=$(prompt_input "Description" "Converted from cron")
RUN_USER=$(prompt_input "Run as user" "root")

SERVICE_FILE="/etc/systemd/system/${UNIT_NAME}.service"
TIMER_FILE="/etc/systemd/system/${UNIT_NAME}.timer"

cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=${DESCRIPTION}

[Service]
Type=oneshot
User=${RUN_USER}
ExecStart=${COMMAND}
StandardOutput=journal
StandardError=journal
EOF

cat > "$TIMER_FILE" <<EOF
[Unit]
Description=${DESCRIPTION} Timer

[Timer]
OnCalendar=${ON_CALENDAR}
Persistent=true

[Install]
WantedBy=timers.target
EOF

log_success "Created:"
echo -e "  $SERVICE_FILE"
echo -e "  $TIMER_FILE"

systemctl daemon-reload
if confirm "Enable and start timer now?"; then
  systemctl enable --now "${UNIT_NAME}.timer"
  systemctl status "${UNIT_NAME}.timer" --no-pager
  log_success "Timer active."
  log_warn "Remember to remove the original cron entry!"
fi
