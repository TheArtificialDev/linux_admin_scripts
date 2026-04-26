#!/usr/bin/env bash
# =============================================================================
# dns_diagnostics.sh — DNS lookup, trace, reverse lookup, and propagation check
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

check_deps dig host nslookup

log_header "DNS Diagnostics"

ACTION=$(menu "DNS Diagnostics" \
  "Forward lookup (A/AAAA)" \
  "Reverse lookup (PTR)" \
  "MX record lookup" \
  "Full DNS trace" \
  "Check against multiple public DNS" \
  "SOA and NS records" \
  "DNSSEC check" \
  "Batch lookup from file")

case "$ACTION" in
  "Forward lookup (A/AAAA)")
    DOMAIN=$(prompt_input "Domain to resolve")
    DNS=$(prompt_input "DNS server (leave blank for system)" "")
    ARGS="${DNS:+@$DNS}"
    log_step "A records"
    dig $ARGS "$DOMAIN" A +short
    log_step "AAAA records"
    dig $ARGS "$DOMAIN" AAAA +short || true ;;

  "Reverse lookup (PTR)")
    IP=$(prompt_input "IP address for PTR lookup")
    log_step "PTR record for $IP"
    dig -x "$IP" +short || host "$IP" ;;

  "MX record lookup")
    DOMAIN=$(prompt_input "Domain for MX lookup")
    dig "$DOMAIN" MX +short | sort -n ;;

  "Full DNS trace")
    DOMAIN=$(prompt_input "Domain to trace")
    log_step "Full DNS resolution trace for $DOMAIN"
    dig "$DOMAIN" +trace ;;

  "Check against multiple public DNS")
    DOMAIN=$(prompt_input "Domain to check")
    RESOLVERS=("8.8.8.8" "8.8.4.4" "1.1.1.1" "1.0.0.1" "9.9.9.9" "208.67.222.222")
    printf "\n  ${BOLD}%-18s  %s${RESET}\n" "DNS Server" "Result"
    separator
    for dns in "${RESOLVERS[@]}"; do
      RESULT=$(dig "@$dns" "$DOMAIN" A +short 2>/dev/null | tr '\n' ' ')
      printf "  %-18s  ${GREEN}%s${RESET}\n" "$dns" "${RESULT:-<no answer>}"
    done ;;

  "SOA and NS records")
    DOMAIN=$(prompt_input "Domain")
    log_step "SOA record"
    dig "$DOMAIN" SOA +short
    log_step "NS records"
    dig "$DOMAIN" NS +short ;;

  "DNSSEC check")
    DOMAIN=$(prompt_input "Domain to check DNSSEC")
    dig "$DOMAIN" DS
    dig "$DOMAIN" DNSKEY
    log_info "Use 'dig +dnssec $DOMAIN A' to verify RRSIGs" ;;

  "Batch lookup from file")
    FILE=$(prompt_input "File with one domain per line")
    [[ ! -f "$FILE" ]] && { log_error "File not found."; exit 1; }
    printf "\n  ${BOLD}%-40s %s${RESET}\n" "DOMAIN" "IP"
    separator
    while IFS= read -r domain; do
      [[ -z "$domain" ]] && continue
      IP=$(dig "$domain" A +short 2>/dev/null | head -1)
      printf "  %-40s ${GREEN}%s${RESET}\n" "$domain" "${IP:-<not found>}"
    done < "$FILE" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
