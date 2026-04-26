#!/usr/bin/env bash
# =============================================================================
# apparmor_manager.sh — Load/unload AppArmor profiles and check violations
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "AppArmor Manager"

if ! command -v aa-status &>/dev/null; then
  log_warn "AppArmor tools not found."
  detect_distro
  [[ "$PKG_MGR" == "apt" ]] && apt-get install -y apparmor apparmor-utils apparmor-profiles
fi

ACTION=$(menu "AppArmor Manager" \
  "Show AppArmor status" \
  "List all profiles and modes" \
  "Set profile to enforce mode" \
  "Set profile to complain mode" \
  "Disable profile" \
  "Load a new profile" \
  "View denials (recent)" \
  "Generate profile for a program" \
  "Reload all profiles")

case "$ACTION" in
  "Show AppArmor status")
    aa-status 2>/dev/null ;;

  "List all profiles and modes")
    aa-status 2>/dev/null | grep -E "enforce|complain" | sed 's/^/  /' ;;

  "Set profile to enforce mode")
    PROFILE=$(prompt_input "Profile or binary path (e.g. /usr/sbin/nginx)")
    aa-enforce "$PROFILE" && log_success "$PROFILE set to enforce mode." ;;

  "Set profile to complain mode")
    PROFILE=$(prompt_input "Profile or binary path")
    aa-complain "$PROFILE" && log_success "$PROFILE set to complain mode (logging only)." ;;

  "Disable profile")
    PROFILE=$(prompt_input "Profile or binary path")
    aa-disable "$PROFILE" && log_success "$PROFILE profile disabled." ;;

  "Load a new profile")
    PROFILE_FILE=$(prompt_input "Path to AppArmor profile file")
    [[ ! -f "$PROFILE_FILE" ]] && { log_error "File not found."; exit 1; }
    cp "$PROFILE_FILE" /etc/apparmor.d/
    apparmor_parser -r "/etc/apparmor.d/$(basename "$PROFILE_FILE")"
    log_success "Profile loaded." ;;

  "View denials (recent)")
    N=$(prompt_input "Number of recent denial lines" "30")
    grep -i "apparmor.*DENIED" /var/log/syslog 2>/dev/null | tail -"$N" | sed 's/^/  /' || \
      journalctl -k 2>/dev/null | grep "apparmor.*DENIED" | tail -"$N" | sed 's/^/  /' || \
      log_info "No AppArmor denials found." ;;

  "Generate profile for a program")
    check_deps aa-genprof
    BINARY=$(prompt_input "Path to binary (e.g. /usr/bin/myapp)")
    log_info "Run the application now to generate its profile."
    aa-genprof "$BINARY" ;;

  "Reload all profiles")
    systemctl reload apparmor 2>/dev/null || apparmor_parser -r /etc/apparmor.d/*
    log_success "All AppArmor profiles reloaded." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
