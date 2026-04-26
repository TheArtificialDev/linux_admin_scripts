#!/usr/bin/env bash
# =============================================================================
# service_dependency_map.sh — Show systemd unit dependency tree
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Service Dependency Map"

UNIT=$(prompt_input "Unit name (e.g. nginx.service, multi-user.target)")
require_var "Unit" "$UNIT"

ACTION=$(menu "Dependency View" \
  "What this unit requires/wants (forward deps)" \
  "What requires/wants this unit (reverse deps)" \
  "Full dependency tree" \
  "Show After/Before ordering" \
  "Show all units in a target")

case "$ACTION" in
  "What this unit requires/wants (forward deps)")
    log_step "Dependencies of $UNIT"
    systemctl show "$UNIT" -p Requires,Wants,BindsTo 2>/dev/null | \
      while IFS='=' read -r key val; do
        echo -e "\n  ${BOLD}${key}:${RESET}"
        echo "$val" | tr ' ' '\n' | sort | sed 's/^/    /'
      done ;;

  "What requires/wants this unit (reverse deps)")
    log_step "Units that depend on $UNIT"
    systemctl show "$UNIT" -p RequiredBy,WantedBy 2>/dev/null | \
      while IFS='=' read -r key val; do
        echo -e "\n  ${BOLD}${key}:${RESET}"
        echo "$val" | tr ' ' '\n' | sort | sed 's/^/    /'
      done ;;

  "Full dependency tree")
    log_step "Full dependency tree for $UNIT"
    systemctl list-dependencies "$UNIT" --no-pager 2>/dev/null ;;

  "Show After/Before ordering")
    log_step "Ordering constraints for $UNIT"
    systemctl show "$UNIT" -p After,Before 2>/dev/null | \
      while IFS='=' read -r key val; do
        echo -e "\n  ${BOLD}${key}:${RESET}"
        echo "$val" | tr ' ' '\n' | sed 's/^/    /'
      done ;;

  "Show all units in a target")
    TARGET=$(prompt_input "Target (e.g. multi-user.target)" "multi-user.target")
    log_step "Units in $TARGET"
    systemctl list-dependencies "$TARGET" --no-pager 2>/dev/null | head -60 ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
