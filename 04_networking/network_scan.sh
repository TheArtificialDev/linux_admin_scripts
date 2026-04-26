#!/usr/bin/env bash
# =============================================================================
# network_scan.sh — Ping sweep and port scan on a subnet
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Network Scanner"

ACTION=$(menu "Network Scanner" \
  "Ping sweep (host discovery)" \
  "Port scan a host (nmap)" \
  "Quick scan top 100 ports" \
  "OS fingerprinting" \
  "Service version detection" \
  "Scan from file of hosts")

case "$ACTION" in
  "Ping sweep (host discovery)")
    SUBNET=$(prompt_input "Subnet (e.g. 192.168.1.0/24)")
    log_step "Scanning $SUBNET for live hosts..."
    ALIVE=0
    # Fast ping sweep without nmap
    IFS='/' read -r BASE PREFIX <<< "$SUBNET"
    IFS='.' read -r O1 O2 O3 O4 <<< "$BASE"
    for i in $(seq 1 254); do
      IP="${O1}.${O2}.${O3}.${i}"
      if ping -c1 -W1 "$IP" &>/dev/null; then
        HOSTNAME=$(getent hosts "$IP" | awk '{print $2}' || true)
        printf "  ${GREEN}●${RESET} %-16s  ${DIM}%s${RESET}\n" "$IP" "${HOSTNAME:-unknown}"
        (( ALIVE++ ))
      fi
    done
    separator
    log_success "Found $ALIVE live host(s)." ;;

  "Port scan a host (nmap)")
    check_deps nmap
    HOST=$(prompt_input "Target host/IP")
    PORT_RANGE=$(prompt_input "Port range" "1-1024")
    log_info "Scanning $HOST ports $PORT_RANGE..."
    nmap -p "$PORT_RANGE" -sV --open "$HOST" ;;

  "Quick scan top 100 ports")
    check_deps nmap
    HOST=$(prompt_input "Target host/IP")
    nmap -F --open "$HOST" ;;

  "OS fingerprinting")
    check_deps nmap
    require_root
    HOST=$(prompt_input "Target host/IP")
    nmap -O "$HOST" ;;

  "Service version detection")
    check_deps nmap
    HOST=$(prompt_input "Target host/IP")
    nmap -sV -p- "$HOST" ;;

  "Scan from file of hosts")
    check_deps nmap
    FILE=$(prompt_input "File with one host/IP per line")
    [[ ! -f "$FILE" ]] && { log_error "File not found."; exit 1; }
    nmap -F --open -iL "$FILE" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
