#!/usr/bin/env bash
# =============================================================================
# firewall_manager.sh — Interactive iptables/nftables/firewalld rule management
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Firewall Manager"

# Detect firewall tool
if command -v firewall-cmd &>/dev/null && systemctl is-active firewalld &>/dev/null; then
  FW_TOOL="firewalld"
elif command -v nft &>/dev/null; then
  FW_TOOL="nftables"
elif command -v iptables &>/dev/null; then
  FW_TOOL="iptables"
else
  log_error "No firewall tool found. Install firewalld, nftables, or iptables."
  exit 1
fi

log_info "Detected firewall: ${BOLD}$FW_TOOL${RESET}"

# ---- firewalld helpers ----
fw_firewalld() {
  local ACTION="$1"
  case "$ACTION" in
    "Show rules")       firewall-cmd --list-all ;;
    "Allow port")
      PORT=$(prompt_input "Port/protocol (e.g. 80/tcp, 443/tcp)")
      ZONE=$(prompt_input "Zone" "public")
      PERM=$(prompt_input "Permanent? [y/n]" "y")
      ARGS="--zone=$ZONE --add-port=$PORT"
      [[ "$PERM" =~ ^[Yy]$ ]] && ARGS="$ARGS --permanent"
      firewall-cmd $ARGS
      firewall-cmd --reload
      log_success "Port $PORT allowed in zone $ZONE." ;;
    "Block port")
      PORT=$(prompt_input "Port/protocol to block (e.g. 23/tcp)")
      ZONE=$(prompt_input "Zone" "public")
      firewall-cmd --zone="$ZONE" --remove-port="$PORT" --permanent
      firewall-cmd --reload
      log_success "Port $PORT blocked." ;;
    "Allow service")
      SERVICE=$(prompt_input "Service name (e.g. http, ssh, mysql)")
      ZONE=$(prompt_input "Zone" "public")
      firewall-cmd --zone="$ZONE" --add-service="$SERVICE" --permanent
      firewall-cmd --reload
      log_success "Service $SERVICE allowed." ;;
    "Block IP")
      IP=$(prompt_input "IP address or CIDR to block")
      firewall-cmd --add-rich-rule="rule family='ipv4' source address='$IP' reject" --permanent
      firewall-cmd --reload
      log_success "IP $IP blocked." ;;
    "List zones") firewall-cmd --list-all-zones ;;
  esac
}

# ---- iptables helpers ----
fw_iptables() {
  local ACTION="$1"
  BACKUP="/tmp/iptables_backup_$(date +%Y%m%d_%H%M%S).rules"
  case "$ACTION" in
    "Show rules")       iptables -L -v -n --line-numbers ;;
    "Allow port")
      PORT=$(prompt_input "Port")
      PROTO=$(prompt_input "Protocol" "tcp")
      iptables -A INPUT -p "$PROTO" --dport "$PORT" -j ACCEPT
      log_success "Allowed $PROTO/$PORT." ;;
    "Block port")
      PORT=$(prompt_input "Port")
      PROTO=$(prompt_input "Protocol" "tcp")
      iptables -A INPUT -p "$PROTO" --dport "$PORT" -j DROP
      log_success "Blocked $PROTO/$PORT." ;;
    "Block IP")
      IP=$(prompt_input "IP to block")
      iptables -A INPUT -s "$IP" -j DROP
      iptables -A OUTPUT -d "$IP" -j DROP
      log_success "IP $IP blocked (in+out)." ;;
    "Save rules")
      iptables-save > "$BACKUP"
      log_success "Rules saved to $BACKUP"
      if [[ -d /etc/iptables ]]; then iptables-save > /etc/iptables/rules.v4; fi ;;
    "Flush all rules")
      log_warn "This will allow ALL traffic!"
      confirm "Flush all iptables rules?" "n" || return
      iptables -F; iptables -X; iptables -Z
      log_success "All rules flushed." ;;
  esac
}

MENU_OPTS=("Show rules" "Allow port" "Block port" "Block IP" "Save rules" "Flush all rules")
[[ "$FW_TOOL" == "firewalld" ]] && MENU_OPTS+=("Allow service" "List zones")

ACTION=$(menu "Firewall Manager ($FW_TOOL)" "${MENU_OPTS[@]}")
[[ "$ACTION" == "exit" ]] && exit 0

case "$FW_TOOL" in
  firewalld) fw_firewalld "$ACTION" ;;
  iptables|nftables) fw_iptables "$ACTION" ;;
esac
