#!/usr/bin/env bash
# =============================================================================
# fail2ban_manager.sh — Install, configure, and manage fail2ban jails
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "fail2ban Manager"

ACTION=$(menu "fail2ban Manager" \
  "Install fail2ban" \
  "Show status of all jails" \
  "Show banned IPs" \
  "Ban an IP manually" \
  "Unban an IP" \
  "Configure SSH jail" \
  "Configure custom jail" \
  "Show fail2ban logs" \
  "Restart fail2ban")

JAIL_LOCAL="/etc/fail2ban/jail.local"

case "$ACTION" in
  "Install fail2ban")
    detect_distro
    [[ "$PKG_MGR" == "apt" ]] && apt-get install -y fail2ban || $PKG_INSTALL fail2ban
    systemctl enable --now fail2ban
    log_success "fail2ban installed and started." ;;

  "Show status of all jails")
    fail2ban-client status 2>/dev/null
    JAILS=$(fail2ban-client status 2>/dev/null | grep "Jail list" | cut -d: -f2 | tr ',' ' ')
    for jail in $JAILS; do
      jail=$(echo "$jail" | tr -d ' ')
      echo -e "\n${BOLD}[$jail]${RESET}"
      fail2ban-client status "$jail" 2>/dev/null | sed 's/^/  /'
    done ;;

  "Show banned IPs")
    JAILS=$(fail2ban-client status 2>/dev/null | grep "Jail list" | cut -d: -f2 | tr ',' ' ')
    for jail in $JAILS; do
      jail=$(echo "$jail" | tr -d ' ')
      BANNED=$(fail2ban-client status "$jail" 2>/dev/null | grep "Banned IP" | cut -d: -f2)
      [[ -n "$BANNED" ]] && echo -e "  ${RED}[$jail]${RESET} $BANNED"
    done ;;

  "Ban an IP manually")
    JAIL=$(prompt_input "Jail name (e.g. sshd)")
    IP=$(prompt_input "IP address to ban")
    fail2ban-client set "$JAIL" banip "$IP"
    log_success "IP $IP banned in jail $JAIL." ;;

  "Unban an IP")
    JAIL=$(prompt_input "Jail name")
    IP=$(prompt_input "IP address to unban")
    fail2ban-client set "$JAIL" unbanip "$IP"
    log_success "IP $IP unbanned from jail $JAIL." ;;

  "Configure SSH jail")
    [[ ! -f "$JAIL_LOCAL" ]] && touch "$JAIL_LOCAL"
    backup_file "$JAIL_LOCAL"
    BANTIME=$(prompt_input "Ban time (e.g. 1h, 1d, -1=permanent)" "1h")
    FINDTIME=$(prompt_input "Find time window (e.g. 10m)" "10m")
    MAXRETRY=$(prompt_input "Max retry attempts before ban" "5")
    IGNOREIP=$(prompt_input "Ignore IPs (space-separated, e.g. 127.0.0.1 192.168.1.0/24)" "127.0.0.1")
    cat >> "$JAIL_LOCAL" <<EOF

[sshd]
enabled = true
bantime  = ${BANTIME}
findtime = ${FINDTIME}
maxretry = ${MAXRETRY}
ignoreip = ${IGNOREIP}
EOF
    fail2ban-client reload
    log_success "SSH jail configured." ;;

  "Configure custom jail")
    [[ ! -f "$JAIL_LOCAL" ]] && touch "$JAIL_LOCAL"
    backup_file "$JAIL_LOCAL"
    JAIL_NAME=$(prompt_input "Jail name (e.g. nginx-http-auth)")
    LOG_PATH=$(prompt_input "Log file path (e.g. /var/log/nginx/error.log)")
    FILTER=$(prompt_input "Filter name (from /etc/fail2ban/filter.d/)")
    PORT=$(prompt_input "Port(s) to block (e.g. http,https or 80,443)")
    BANTIME=$(prompt_input "Ban time" "1h")
    MAXRETRY=$(prompt_input "Max retries" "5")
    cat >> "$JAIL_LOCAL" <<EOF

[${JAIL_NAME}]
enabled  = true
port     = ${PORT}
filter   = ${FILTER}
logpath  = ${LOG_PATH}
bantime  = ${BANTIME}
maxretry = ${MAXRETRY}
EOF
    fail2ban-client reload
    log_success "Jail '$JAIL_NAME' configured." ;;

  "Show fail2ban logs")
    LINES=$(prompt_input "Lines to show" "50")
    journalctl -u fail2ban -n "$LINES" --no-pager 2>/dev/null || \
      tail -"$LINES" /var/log/fail2ban.log 2>/dev/null ;;

  "Restart fail2ban")
    systemctl restart fail2ban
    log_success "fail2ban restarted."
    fail2ban-client status ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
