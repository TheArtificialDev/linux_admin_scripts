#!/usr/bin/env bash
# =============================================================================
# ssl_certificate_checker.sh — Check SSL cert expiry for domains
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

check_deps openssl

log_header "SSL Certificate Checker"

WARN_DAYS=$(prompt_input "Warn if certificate expires within N days" "30")

check_cert() {
  local domain="$1"
  local port="${2:-443}"
  local timeout=10

  CERT_INFO=$(echo | timeout "$timeout" openssl s_client -servername "$domain" \
    -connect "${domain}:${port}" 2>/dev/null | openssl x509 -noout -dates -subject -issuer 2>/dev/null)

  if [[ -z "$CERT_INFO" ]]; then
    printf "  ${RED}UNREACHABLE${RESET}  %-40s\n" "$domain:$port"
    return
  fi

  NOT_AFTER=$(echo "$CERT_INFO" | grep "notAfter" | cut -d= -f2)
  SUBJECT=$(echo "$CERT_INFO" | grep "subject" | sed 's/subject=//')
  ISSUER=$(echo "$CERT_INFO" | grep "issuer" | sed 's/issuer=//')

  EXPIRY_TS=$(date -d "$NOT_AFTER" +%s 2>/dev/null || date -jf "%b %d %T %Y %Z" "$NOT_AFTER" +%s 2>/dev/null)
  NOW_TS=$(date +%s)
  DAYS_LEFT=$(( (EXPIRY_TS - NOW_TS) / 86400 ))

  if   (( DAYS_LEFT < 0 ));         then STATUS="${RED}EXPIRED${RESET}    "
  elif (( DAYS_LEFT <= WARN_DAYS )); then STATUS="${YELLOW}EXPIRING${RESET}   "
  else                                    STATUS="${GREEN}OK${RESET}         "; fi

  printf "  %s %-40s %s days  (expires: %s)\n" "$STATUS" "${domain}:${port}" "$DAYS_LEFT" "$NOT_AFTER"
  echo -e "         ${DIM}Subject: $SUBJECT${RESET}"
  echo -e "         ${DIM}Issuer : $ISSUER${RESET}"
}

ACTION=$(menu "Certificate Checker" \
  "Check single domain" \
  "Check list of domains from file" \
  "Check local certificate file" \
  "Monitor domains continuously")

case "$ACTION" in
  "Check single domain")
    DOMAIN=$(prompt_input "Domain (e.g. example.com)")
    PORT=$(prompt_input "Port" "443")
    check_cert "$DOMAIN" "$PORT" ;;

  "Check list of domains from file")
    FILE=$(prompt_input "File with one domain per line (optionally domain:port)")
    [[ ! -f "$FILE" ]] && { log_error "File not found."; exit 1; }
    separator
    while IFS= read -r line; do
      [[ -z "$line" || "$line" =~ ^# ]] && continue
      DOMAIN=$(echo "$line" | cut -d: -f1)
      PORT=$(echo "$line" | cut -d: -f2 -s)
      check_cert "$DOMAIN" "${PORT:-443}"
    done < "$FILE" ;;

  "Check local certificate file")
    CERT_FILE=$(prompt_input "Path to .pem/.crt file")
    [[ ! -f "$CERT_FILE" ]] && { log_error "File not found."; exit 1; }
    openssl x509 -in "$CERT_FILE" -noout -text | grep -E "Subject:|Issuer:|Not Before|Not After" ;;

  "Monitor domains continuously")
    FILE=$(prompt_input "File with domains")
    INTERVAL=$(prompt_input "Check interval in seconds" "3600")
    while true; do
      clear
      log_header "SSL Certificate Monitor — $(date)"
      while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        DOMAIN=$(echo "$line" | cut -d: -f1)
        PORT=$(echo "$line" | cut -d: -f2 -s)
        check_cert "$DOMAIN" "${PORT:-443}"
      done < "$FILE"
      echo -e "\n${DIM}Next check in ${INTERVAL}s — press Ctrl+C to stop${RESET}"
      sleep "$INTERVAL"
    done ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
