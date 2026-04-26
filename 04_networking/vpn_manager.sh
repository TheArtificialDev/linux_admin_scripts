#!/usr/bin/env bash
# =============================================================================
# vpn_manager.sh — Connect/disconnect OpenVPN or WireGuard VPN tunnels
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "VPN Manager"

detect_vpn_type() {
  if command -v wg &>/dev/null; then echo "wireguard"
  elif command -v openvpn &>/dev/null; then echo "openvpn"
  else echo "none"; fi
}

VPN_TYPE=$(detect_vpn_type)
log_info "Detected VPN tools: OpenVPN=$(command -v openvpn &>/dev/null && echo yes || echo no) | WireGuard=$(command -v wg &>/dev/null && echo yes || echo no)"

ACTION=$(menu "VPN Manager" \
  "Connect OpenVPN" \
  "Disconnect OpenVPN" \
  "WireGuard: bring up interface" \
  "WireGuard: bring down interface" \
  "WireGuard: show status" \
  "WireGuard: add peer" \
  "Show VPN status" \
  "Check public IP (before/after)")

case "$ACTION" in
  "Connect OpenVPN")
    check_deps openvpn
    CONF=$(prompt_input "Path to .ovpn config file")
    [[ ! -f "$CONF" ]] && { log_error "Config file not found."; exit 1; }
    LOG="/var/log/openvpn_$(basename "$CONF" .ovpn).log"
    nohup openvpn --config "$CONF" --daemon --log "$LOG" 2>/dev/null
    sleep 3
    if pgrep openvpn &>/dev/null; then
      log_success "OpenVPN connected. Log: $LOG"
      ip addr show tun0 2>/dev/null || ip addr show | grep tun
    else
      log_error "OpenVPN failed. Check log: $LOG"
    fi ;;

  "Disconnect OpenVPN")
    if pgrep openvpn &>/dev/null; then
      pkill openvpn
      log_success "OpenVPN disconnected."
    else
      log_warn "OpenVPN is not running."
    fi ;;

  "WireGuard: bring up interface")
    check_deps wg wg-quick
    WG_IFACE=$(prompt_input "WireGuard interface (e.g. wg0)")
    WG_CONF="/etc/wireguard/${WG_IFACE}.conf"
    [[ ! -f "$WG_CONF" ]] && { log_error "Config not found: $WG_CONF"; exit 1; }
    wg-quick up "$WG_IFACE"
    log_success "WireGuard $WG_IFACE is up."
    wg show "$WG_IFACE" ;;

  "WireGuard: bring down interface")
    check_deps wg-quick
    WG_IFACE=$(prompt_input "WireGuard interface to bring down")
    wg-quick down "$WG_IFACE"
    log_success "WireGuard $WG_IFACE is down." ;;

  "WireGuard: show status")
    check_deps wg
    wg show ;;

  "WireGuard: add peer")
    check_deps wg
    WG_IFACE=$(prompt_input "WireGuard interface (e.g. wg0)")
    WG_CONF="/etc/wireguard/${WG_IFACE}.conf"
    PEER_PUBKEY=$(prompt_input "Peer public key")
    PEER_ALLOWED=$(prompt_input "Allowed IPs (e.g. 10.0.0.2/32)")
    PEER_ENDPOINT=$(prompt_input "Peer endpoint (IP:port, leave blank if not routable)" "")
    backup_file "$WG_CONF"
    {
      echo ""
      echo "[Peer]"
      echo "PublicKey = $PEER_PUBKEY"
      echo "AllowedIPs = $PEER_ALLOWED"
      [[ -n "$PEER_ENDPOINT" ]] && echo "Endpoint = $PEER_ENDPOINT"
    } >> "$WG_CONF"
    wg addconf "$WG_IFACE" <(grep -A5 '\[Peer\]' "$WG_CONF" | tail -5) 2>/dev/null || \
      wg-quick strip "$WG_IFACE" | wg syncconf "$WG_IFACE" /dev/stdin
    log_success "Peer added to $WG_IFACE." ;;

  "Show VPN status")
    echo -e "\n${BOLD}VPN Interfaces:${RESET}"
    ip addr show | grep -E "^[0-9]+: (tun|wg|vpn)" -A 3 || echo "  No VPN interfaces found."
    echo -e "\n${BOLD}Routing changes:${RESET}"
    ip route show | grep -v "^default" | grep -v "link" | head -20 ;;

  "Check public IP (before/after)")
    log_info "Current public IP:"
    curl -s https://ifconfig.me 2>/dev/null || curl -s https://api.ipify.org 2>/dev/null || \
      dig +short myip.opendns.com @resolver1.opendns.com
    echo "" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
