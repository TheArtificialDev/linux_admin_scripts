#!/usr/bin/env bash
# =============================================================================
# traffic_shaper.sh — Apply tc qdisc rules for bandwidth limiting
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
check_deps tc ip

log_header "Traffic Shaper (tc)"

log_step "Current interfaces"
ip -o link show | awk -F': ' '{print "  " $2}' | grep -v lo

ACTION=$(menu "Traffic Shaper" \
  "Apply bandwidth limit on interface" \
  "Apply limit per destination IP" \
  "Show current rules" \
  "Remove all rules on interface" \
  "Simulate network delay (testing)")

case "$ACTION" in
  "Apply bandwidth limit on interface")
    IFACE=$(prompt_input "Interface (e.g. eth0)")
    RATE=$(prompt_input "Max bandwidth (e.g. 100mbit, 50kbit)")
    BURST=$(prompt_input "Burst size (e.g. 10kb)" "10kb")
    tc qdisc del dev "$IFACE" root 2>/dev/null || true
    tc qdisc add dev "$IFACE" root handle 1: tbf rate "$RATE" burst "$BURST" latency 400ms
    log_success "Bandwidth limited to $RATE on $IFACE."
    tc qdisc show dev "$IFACE" ;;

  "Apply limit per destination IP")
    IFACE=$(prompt_input "Interface")
    DEST_IP=$(prompt_input "Destination IP to limit")
    RATE=$(prompt_input "Rate (e.g. 1mbit)")
    # Create parent qdisc
    tc qdisc add dev "$IFACE" root handle 1: htb default 12 2>/dev/null || true
    tc class add dev "$IFACE" parent 1: classid 1:1 htb rate 1gbit
    tc class add dev "$IFACE" parent 1:1 classid 1:10 htb rate "$RATE"
    tc filter add dev "$IFACE" protocol ip parent 1:0 prio 1 u32 \
      match ip dst "${DEST_IP}/32" flowid 1:10
    log_success "Traffic to $DEST_IP limited to $RATE on $IFACE." ;;

  "Show current rules")
    IFACE=$(prompt_input "Interface (leave blank for all)" "")
    if [[ -z "$IFACE" ]]; then
      for iface in $(ip -o link show | awk -F': ' '{print $2}' | grep -v lo); do
        echo -e "\n${BOLD}$iface:${RESET}"
        tc qdisc show dev "$iface" 2>/dev/null | sed 's/^/  /'
      done
    else
      tc qdisc show dev "$IFACE"
      tc class show dev "$IFACE"
      tc filter show dev "$IFACE"
    fi ;;

  "Remove all rules on interface")
    IFACE=$(prompt_input "Interface to clear (e.g. eth0)")
    tc qdisc del dev "$IFACE" root 2>/dev/null && log_success "All tc rules removed from $IFACE." || \
      log_warn "No rules found on $IFACE." ;;

  "Simulate network delay (testing)")
    IFACE=$(prompt_input "Interface")
    DELAY=$(prompt_input "Delay in ms (e.g. 100)" "100")
    JITTER=$(prompt_input "Jitter in ms (e.g. 10)" "10")
    LOSS=$(prompt_input "Packet loss % (e.g. 5)" "0")
    tc qdisc del dev "$IFACE" root 2>/dev/null || true
    tc qdisc add dev "$IFACE" root netem delay "${DELAY}ms" "${JITTER}ms" loss "${LOSS}%"
    log_success "Network emulation: delay=${DELAY}ms jitter=${JITTER}ms loss=${LOSS}% on $IFACE"
    log_warn "Remember to remove with 'tc qdisc del dev $IFACE root' when done." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
