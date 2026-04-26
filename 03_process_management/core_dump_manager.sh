#!/usr/bin/env bash
# =============================================================================
# core_dump_manager.sh — Configure core dump paths and analyze existing dumps
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Core Dump Manager"

ACTION=$(menu "Core Dump Manager" \
  "Show current core dump settings" \
  "Enable core dumps (set ulimit)" \
  "Configure core dump path pattern" \
  "List existing core dumps" \
  "Analyze a core dump (gdb)" \
  "Clean old core dumps" \
  "Disable core dumps")

case "$ACTION" in
  "Show current core dump settings")
    log_step "ulimit core size"
    ulimit -c
    log_step "kernel.core_pattern"
    cat /proc/sys/kernel/core_pattern
    log_step "kernel.core_uses_pid"
    cat /proc/sys/kernel/core_uses_pid
    log_step "systemd-coredump (if configured)"
    [[ -f /etc/systemd/coredump.conf ]] && cat /etc/systemd/coredump.conf || echo "  Not configured" ;;

  "Enable core dumps (set ulimit)")
    SIZE=$(prompt_input "Core dump size limit (bytes, 'unlimited', or 0=disabled)" "unlimited")
    ulimit -c "$SIZE"
    log_success "Core dump size set to: $SIZE (current session)"
    if confirm "Make permanent (add to /etc/security/limits.conf)?"; then
      backup_file /etc/security/limits.conf
      grep -v "core" /etc/security/limits.conf > /tmp/limits_new
      echo "* soft core $SIZE" >> /tmp/limits_new
      echo "* hard core $SIZE" >> /tmp/limits_new
      mv /tmp/limits_new /etc/security/limits.conf
      log_success "Added to /etc/security/limits.conf"
    fi ;;

  "Configure core dump path pattern")
    CURRENT=$(cat /proc/sys/kernel/core_pattern)
    log_info "Current pattern: $CURRENT"
    PATTERN=$(prompt_input "New core pattern" "/var/crash/core.%e.%p.%t")
    CORE_DIR=$(dirname "$PATTERN" | sed 's/%[a-z]*//g')
    mkdir -p "$CORE_DIR"
    echo "$PATTERN" > /proc/sys/kernel/core_pattern
    sysctl -w "kernel.core_pattern=$PATTERN"
    if confirm "Make persistent (/etc/sysctl.conf)?"; then
      sed -i '/kernel.core_pattern/d' /etc/sysctl.conf
      echo "kernel.core_pattern = $PATTERN" >> /etc/sysctl.conf
      log_success "Persistent core pattern set."
    fi ;;

  "List existing core dumps")
    log_step "Core dumps in /var/crash"
    find /var/crash /tmp /var/lib/systemd/coredump -name "core*" 2>/dev/null | while read -r f; do
      SIZE=$(du -sh "$f" 2>/dev/null | cut -f1)
      DATE=$(stat -c '%y' "$f" 2>/dev/null | cut -d. -f1)
      echo -e "  ${BOLD}$f${RESET}  ${DIM}$SIZE  $DATE${RESET}"
    done || log_info "No core dumps found."
    # Also check journalctl for systemd-coredump
    command -v coredumpctl &>/dev/null && coredumpctl list 2>/dev/null || true ;;

  "Analyze a core dump (gdb)")
    check_deps gdb
    CORE_FILE=$(prompt_input "Path to core dump file")
    [[ ! -f "$CORE_FILE" ]] && { log_error "File not found: $CORE_FILE"; exit 1; }
    BINARY=$(prompt_input "Path to the crashed binary (optional, press Enter to skip)" "")
    if [[ -n "$BINARY" ]]; then
      gdb "$BINARY" "$CORE_FILE"
    else
      gdb "$CORE_FILE"
    fi ;;

  "Clean old core dumps")
    DAYS=$(prompt_input "Delete core dumps older than N days" "7")
    find /var/crash /tmp /var/lib/systemd/coredump -name "core*" -mtime +"$DAYS" 2>/dev/null | \
      while read -r f; do
        echo -e "  ${RED}Removing${RESET}: $f"
        rm -f "$f"
      done
    log_success "Old core dumps removed." ;;

  "Disable core dumps")
    sysctl -w kernel.core_pattern=/dev/null
    echo "kernel.core_pattern = /dev/null" >> /etc/sysctl.conf
    log_success "Core dumps disabled (pattern set to /dev/null)." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
