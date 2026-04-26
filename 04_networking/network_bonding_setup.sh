#!/usr/bin/env bash
# =============================================================================
# network_bonding_setup.sh — Configure NIC bonding/teaming for redundancy
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Network Bonding Setup"

log_step "Available interfaces"
ip -o link show | awk -F': ' '{print "  " $2}' | grep -v lo

ACTION=$(menu "Bonding Setup" \
  "Create bond (active-backup)" \
  "Create bond (802.3ad LACP)" \
  "Create bond (round-robin)" \
  "Show bond status" \
  "Remove bond" \
  "Create team (NetworkManager)")

case "$ACTION" in
  "Create bond (active-backup)"|"Create bond (802.3ad LACP)"|"Create bond (round-robin)")
    case "$ACTION" in
      "Create bond (active-backup)")  MODE="active-backup" ;;
      "Create bond (802.3ad LACP)")   MODE="802.3ad" ;;
      "Create bond (round-robin)")    MODE="balance-rr" ;;
    esac

    BOND_NAME=$(prompt_input "Bond interface name" "bond0")
    SLAVES=$(prompt_input "Slave interfaces (space-separated, e.g. eth1 eth2)")
    IP_CIDR=$(prompt_input "IP address for bond (CIDR)" "")
    GW=$(prompt_input "Gateway (leave blank to skip)" "")

    # Load bonding module
    modprobe bonding mode="$MODE"

    if command -v nmcli &>/dev/null; then
      # Use NetworkManager
      nmcli con add type bond con-name "$BOND_NAME" ifname "$BOND_NAME" \
        bond.options "mode=$MODE,miimon=100"
      for iface in $SLAVES; do
        nmcli con add type ethernet slave-type bond con-name "${BOND_NAME}-slave-${iface}" \
          ifname "$iface" master "$BOND_NAME"
      done
      [[ -n "$IP_CIDR" ]] && nmcli con mod "$BOND_NAME" ipv4.addresses "$IP_CIDR" ipv4.method manual
      [[ -n "$GW" ]] && nmcli con mod "$BOND_NAME" ipv4.gateway "$GW"
      nmcli con up "$BOND_NAME"
      log_success "Bond $BOND_NAME ($MODE) created via NetworkManager."
    else
      # Manual using ip commands (temporary)
      ip link add "$BOND_NAME" type bond mode "$MODE"
      for iface in $SLAVES; do
        ip link set "$iface" down
        ip link set "$iface" master "$BOND_NAME"
      done
      ip link set "$BOND_NAME" up
      [[ -n "$IP_CIDR" ]] && ip addr add "$IP_CIDR" dev "$BOND_NAME"
      [[ -n "$GW" ]] && ip route replace default via "$GW"
      log_success "Bond $BOND_NAME ($MODE) created (temporary — configure netplan/ifcfg for persistence)."
    fi

    cat /proc/net/bonding/"$BOND_NAME" 2>/dev/null || true ;;

  "Show bond status")
    for bond in /proc/net/bonding/*; do
      [[ -f "$bond" ]] && { log_step "$(basename "$bond")"; cat "$bond"; }
    done || log_warn "No bonds found." ;;

  "Remove bond")
    BOND_NAME=$(prompt_input "Bond to remove (e.g. bond0)")
    if command -v nmcli &>/dev/null; then
      nmcli con down "$BOND_NAME" 2>/dev/null || true
      nmcli con del "$BOND_NAME" 2>/dev/null || true
    else
      ip link set "$BOND_NAME" down
      ip link del "$BOND_NAME"
    fi
    log_success "Bond $BOND_NAME removed." ;;

  "Create team (NetworkManager)")
    check_deps nmcli
    TEAM_NAME=$(prompt_input "Team interface name" "team0")
    RUNNER=$(prompt_input "Runner (activebackup/roundrobin/lacp)" "activebackup")
    PORTS=$(prompt_input "Port interfaces (space-separated)")
    nmcli con add type team con-name "$TEAM_NAME" ifname "$TEAM_NAME" \
      team.runner "$RUNNER"
    for iface in $PORTS; do
      nmcli con add type team-slave con-name "${TEAM_NAME}-port-${iface}" \
        ifname "$iface" master "$TEAM_NAME"
    done
    nmcli con up "$TEAM_NAME"
    log_success "Team $TEAM_NAME created." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
