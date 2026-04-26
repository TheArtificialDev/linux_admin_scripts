#!/usr/bin/env bash
# =============================================================================
# selinux_manager.sh — Get/set SELinux mode and troubleshoot AVC denials
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "SELinux Manager"

if ! command -v getenforce &>/dev/null; then
  log_warn "SELinux tools not found. Is this an RHEL/CentOS/Fedora system?"
  detect_distro
  [[ "$PKG_MGR" =~ dnf|yum ]] && $PKG_INSTALL policycoreutils policycoreutils-python-utils setools-console
fi

log_step "Current SELinux status"
sestatus 2>/dev/null || getenforce 2>/dev/null

ACTION=$(menu "SELinux Manager" \
  "Show SELinux status" \
  "Set mode (Enforcing/Permissive/Disabled)" \
  "Show recent AVC denials" \
  "Analyze AVC denial (audit2why)" \
  "Generate policy module from AVC denial" \
  "List booleans" \
  "Toggle boolean" \
  "Show context of a file" \
  "Restore file context")

case "$ACTION" in
  "Show SELinux status") sestatus ;;

  "Set mode (Enforcing/Permissive/Disabled)")
    CURRENT=$(getenforce)
    log_info "Current mode: $CURRENT"
    MODE=$(menu "Select mode" "Enforcing" "Permissive" "Disabled (requires reboot)")
    case "$MODE" in
      "Enforcing")  setenforce 1; log_success "SELinux set to Enforcing." ;;
      "Permissive") setenforce 0; log_warn "SELinux set to Permissive (logging only)." ;;
      "Disabled (requires reboot)")
        backup_file /etc/selinux/config
        sed -i 's/^SELINUX=.*/SELINUX=disabled/' /etc/selinux/config
        log_warn "SELinux will be disabled after reboot."
        confirm "Reboot now?" "n" && reboot ;;
      exit) exit 0 ;;
    esac ;;

  "Show recent AVC denials")
    N=$(prompt_input "Number of recent denials" "20")
    audit2allow -a 2>/dev/null | head -"$N" || \
      grep "avc:  denied" /var/log/audit/audit.log 2>/dev/null | tail -"$N" | sed 's/^/  /' ;;

  "Analyze AVC denial (audit2why)")
    log_info "Paste an AVC denial log line, then press Enter twice:"
    AVC_LINE=$(cat)
    echo "$AVC_LINE" | audit2why 2>/dev/null || echo "$AVC_LINE" | audit2allow -w ;;

  "Generate policy module from AVC denial")
    MODULE_NAME=$(prompt_input "Module name")
    log_info "Generating policy from recent AVC denials in /var/log/audit/audit.log..."
    grep "avc:  denied" /var/log/audit/audit.log | \
      audit2allow -M "$MODULE_NAME"
    semodule -i "${MODULE_NAME}.pp"
    log_success "Policy module '$MODULE_NAME' loaded." ;;

  "List booleans")
    FILTER=$(prompt_input "Filter (leave blank for all)" "")
    if [[ -n "$FILTER" ]]; then
      getsebool -a 2>/dev/null | grep "$FILTER" | sed 's/^/  /'
    else
      getsebool -a 2>/dev/null | less
    fi ;;

  "Toggle boolean")
    getsebool -a | head -20
    BOOL=$(prompt_input "Boolean name")
    getsebool "$BOOL"
    CURRENT=$(getsebool "$BOOL" | awk '{print $3}')
    NEW_VAL=$([[ "$CURRENT" == "on" ]] && echo "off" || echo "on")
    PERSIST=$(prompt_input "Make permanent? [y/n]" "y")
    [[ "$PERSIST" =~ ^[Yy]$ ]] && OPT="-P" || OPT=""
    setsebool $OPT "$BOOL" "$NEW_VAL"
    log_success "Boolean '$BOOL' set to $NEW_VAL." ;;

  "Show context of a file")
    FILE=$(prompt_input "File or directory path")
    ls -Z "$FILE" ;;

  "Restore file context")
    PATH_TO_FIX=$(prompt_input "Path to restore context for")
    restorecon -Rv "$PATH_TO_FIX"
    log_success "Context restored for $PATH_TO_FIX." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
