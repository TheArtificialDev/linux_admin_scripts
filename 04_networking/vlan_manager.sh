#!/usr/bin/env bash
# =============================================================================
# vlan_manager.sh — Create and manage VLAN interfaces
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "VLAN Manager"

log_step "Current interfaces"
ip -o link show | awk -F': ' '{print "  " $2}'

ACTION=$(menu "VLAN Manager" \
  "Create VLAN interface" \
  "Assign IP to VLAN" \
  "List VLAN interfaces" \
  "Remove VLAN interface" \
  "Make VLAN persistent (netplan)")

case "$ACTION" in
  "Create VLAN interface")
    PARENT=$(prompt_input "Parent interface (e.g. eth0, ens33)")
    VLAN_ID=$(prompt_input "VLAN ID (1-4094)")
    VLAN_IFACE="${PARENT}.${VLAN_ID}"
    if ip link show "$VLAN_IFACE" &>/dev/null; then
      log_warn "VLAN interface $VLAN_IFACE already exists."
    else
      ip link add link "$PARENT" name "$VLAN_IFACE" type vlan id "$VLAN_ID"
      ip link set "$VLAN_IFACE" up
      log_success "VLAN interface $VLAN_IFACE created."
    fi
    ip link show "$VLAN_IFACE" ;;

  "Assign IP to VLAN")
    ip link show | grep '\.' | awk '{print "  "$2}' | sed 's/://'
    VLAN_IFACE=$(prompt_input "VLAN interface (e.g. eth0.100)")
    IP_CIDR=$(prompt_input "IP/CIDR (e.g. 192.168.100.1/24)")
    ip addr add "$IP_CIDR" dev "$VLAN_IFACE" 2>/dev/null || \
      log_warn "IP may already be assigned."
    log_success "IP $IP_CIDR assigned to $VLAN_IFACE"
    ip addr show "$VLAN_IFACE" ;;

  "List VLAN interfaces")
    log_step "VLAN interfaces"
    ip -d link show | grep -A1 "vlan" | grep -v "^--$" | sed 's/^/  /' || \
      log_info "No VLAN interfaces found." ;;

  "Remove VLAN interface")
    VLAN_IFACE=$(prompt_input "VLAN interface to remove (e.g. eth0.100)")
    ip link set "$VLAN_IFACE" down
    ip link del "$VLAN_IFACE"
    log_success "VLAN interface $VLAN_IFACE removed." ;;

  "Make VLAN persistent (netplan)")
    check_deps netplan
    PARENT=$(prompt_input "Parent interface")
    VLAN_ID=$(prompt_input "VLAN ID")
    IP_CIDR=$(prompt_input "IP/CIDR for VLAN")
    GW=$(prompt_input "Gateway (leave blank to skip)" "")
    VLAN_IFACE="${PARENT}.${VLAN_ID}"
    NETPLAN_FILE="/etc/netplan/99-vlan-${VLAN_IFACE}.yaml"
    cat > "$NETPLAN_FILE" <<EOF
network:
  version: 2
  vlans:
    ${VLAN_IFACE}:
      id: ${VLAN_ID}
      link: ${PARENT}
      dhcp4: no
      addresses: [${IP_CIDR}]
      ${GW:+gateway4: ${GW}}
EOF
    netplan apply
    log_success "VLAN $VLAN_IFACE configured persistently via netplan." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
