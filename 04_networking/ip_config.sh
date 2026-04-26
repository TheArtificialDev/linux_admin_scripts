#!/usr/bin/env bash
# =============================================================================
# ip_config.sh — View/set static IP, gateway, DNS (NetworkManager or ip cmd)
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "IP Configuration"

show_interfaces() {
  log_step "Network interfaces"
  ip -o addr show | awk '{printf "  %-12s %-8s %s\n", $2, $3, $4}'
  echo ""
  ip route show | sed 's/^/  /'
}

NM_AVAILABLE=false
command -v nmcli &>/dev/null && NM_AVAILABLE=true

ACTION=$(menu "IP Configuration" \
  "Show current IP/route configuration" \
  "Set temporary IP address" \
  "Set static IP (NetworkManager)" \
  "Set static IP (netplan)" \
  "Add default gateway" \
  "Configure DNS servers" \
  "Flush IP on interface" \
  "Show ARP table")

case "$ACTION" in
  "Show current IP/route configuration") show_interfaces ;;

  "Set temporary IP address")
    show_interfaces
    IFACE=$(prompt_input "Interface (e.g. eth0, ens33)")
    IP_CIDR=$(prompt_input "IP/CIDR (e.g. 192.168.1.100/24)")
    ip addr add "$IP_CIDR" dev "$IFACE" 2>/dev/null || log_warn "IP may already be assigned."
    ip link set "$IFACE" up
    log_success "IP $IP_CIDR assigned to $IFACE (temporary — lost on reboot)."
    ip addr show "$IFACE" ;;

  "Set static IP (NetworkManager)")
    [[ "$NM_AVAILABLE" == false ]] && { log_error "NetworkManager not found."; exit 1; }
    nmcli device status
    CONN=$(prompt_input "Connection name (from nmcli)")
    IP_CIDR=$(prompt_input "Static IP/CIDR (e.g. 192.168.1.100/24)")
    GW=$(prompt_input "Gateway (e.g. 192.168.1.1)")
    DNS=$(prompt_input "DNS servers (comma-separated)" "8.8.8.8,8.8.4.4")
    nmcli con mod "$CONN" ipv4.addresses "$IP_CIDR"
    nmcli con mod "$CONN" ipv4.gateway "$GW"
    nmcli con mod "$CONN" ipv4.dns "$DNS"
    nmcli con mod "$CONN" ipv4.method manual
    nmcli con up "$CONN"
    log_success "Static IP configured via NetworkManager." ;;

  "Set static IP (netplan)")
    check_deps netplan
    IFACE=$(prompt_input "Interface (e.g. ens33)")
    IP_CIDR=$(prompt_input "Static IP/CIDR")
    GW=$(prompt_input "Gateway")
    DNS=$(prompt_input "DNS (space-separated)" "8.8.8.8 8.8.4.4")
    NETPLAN_FILE="/etc/netplan/99-static-${IFACE}.yaml"
    cat > "$NETPLAN_FILE" <<EOF
network:
  version: 2
  ethernets:
    ${IFACE}:
      dhcp4: no
      addresses: [${IP_CIDR}]
      gateway4: ${GW}
      nameservers:
        addresses: [${DNS// /, }]
EOF
    netplan apply
    log_success "Static IP applied via netplan: $NETPLAN_FILE" ;;

  "Add default gateway")
    GW=$(prompt_input "Gateway IP")
    ip route add default via "$GW" 2>/dev/null || ip route replace default via "$GW"
    log_success "Default gateway set to $GW"
    ip route show | grep default ;;

  "Configure DNS servers")
    DNS1=$(prompt_input "Primary DNS" "8.8.8.8")
    DNS2=$(prompt_input "Secondary DNS" "1.1.1.1")
    if command -v resolvectl &>/dev/null; then
      IFACE=$(prompt_input "Interface for DNS")
      resolvectl dns "$IFACE" "$DNS1" "$DNS2"
      log_success "DNS set via resolvectl."
    else
      backup_file /etc/resolv.conf
      { echo "nameserver $DNS1"; echo "nameserver $DNS2"; } > /etc/resolv.conf
      log_success "DNS written to /etc/resolv.conf."
    fi ;;

  "Flush IP on interface")
    show_interfaces
    IFACE=$(prompt_input "Interface to flush")
    ip addr flush dev "$IFACE"
    log_success "IPs flushed from $IFACE."
    ip addr show "$IFACE" ;;

  "Show ARP table")
    log_step "ARP / neighbor table"
    ip neigh show ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
