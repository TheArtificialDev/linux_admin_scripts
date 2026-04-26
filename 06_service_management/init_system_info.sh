#!/usr/bin/env bash
# =============================================================================
# init_system_info.sh — Detect init system and show runlevel/target info
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Init System Information"

# Detect init
INIT_BIN=$(readlink -f /sbin/init 2>/dev/null || ls -la /sbin/init 2>/dev/null | awk '{print $NF}')
if [[ "$INIT_BIN" =~ systemd ]]; then INIT="systemd"
elif command -v upstart &>/dev/null; then INIT="upstart"
else INIT="sysv"; fi

log_info "Init system: ${BOLD}$INIT${RESET}"

case "$INIT" in
  systemd)
    log_step "Default target (boot target)"
    systemctl get-default
    log_step "Current target"
    systemctl list-units --type=target --state=active --no-legend | head -10
    log_step "Active units summary"
    systemctl list-units --no-pager --no-legend | awk '{
      if ($3 == "active") green="\033[0;32m"; else green="\033[0;31m"
      printf "  %s%-12s\033[0m %-8s %-8s %s\n", green, $1, $2, $3, $4
    }' | head -30
    log_step "Systemd version and features"
    systemctl --version | head -5
    log_step "Change default target")
    if confirm "Change default boot target?"; then
      TARGET=$(menu "Select target" \
        "multi-user.target (no GUI)" \
        "graphical.target (GUI)" \
        "rescue.target (single user)" \
        "poweroff.target" \
        "reboot.target")
      [[ "$TARGET" != "exit" ]] && {
        systemctl set-default "$TARGET"
        log_success "Default target set to: $TARGET"
      }
    fi ;;
  upstart)
    log_step "Runlevel"
    runlevel
    initctl list ;;
  sysv)
    log_step "Current runlevel"
    runlevel
    who -r
    ls /etc/rc*.d/ 2>/dev/null | head -20 ;;
esac
