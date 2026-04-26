#!/usr/bin/env bash
# =============================================================================
# connectivity_tester.sh — Test connectivity to a list of hosts/ports
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Connectivity Tester"

ACTION=$(menu "Connectivity Tester" \
  "Test hosts from a file" \
  "Test a single host" \
  "Test TCP port on host" \
  "HTTP/HTTPS endpoint test" \
  "Traceroute to host")

test_host() {
  local host="$1" port="${2:-}" http="${3:-}"
  if [[ -n "$http" ]]; then
    RESP=$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "$host" 2>/dev/null || echo "000")
    if [[ "$RESP" =~ ^2|^3 ]]; then
      printf "  ${GREEN}● HTTP $RESP${RESET}  %s\n" "$host"
    else
      printf "  ${RED}✗ HTTP $RESP${RESET}  %s\n" "$host"
    fi
  elif [[ -n "$port" ]]; then
    if timeout 3 bash -c "</dev/tcp/$host/$port" 2>/dev/null; then
      printf "  ${GREEN}● OPEN${RESET}   %s:%s\n" "$host" "$port"
    else
      printf "  ${RED}✗ CLOSED${RESET} %s:%s\n" "$host" "$port"
    fi
  else
    if ping -c1 -W2 "$host" &>/dev/null; then
      RTT=$(ping -c1 -W2 "$host" 2>/dev/null | grep -oP 'time=\K[0-9.]+')
      printf "  ${GREEN}● ALIVE${RESET}  %-30s ${DIM}${RTT}ms${RESET}\n" "$host"
    else
      printf "  ${RED}✗ DEAD${RESET}   %s\n" "$host"
    fi
  fi
}

case "$ACTION" in
  "Test hosts from a file")
    FILE=$(prompt_input "File with entries (host, host:port, or http://url)")
    [[ ! -f "$FILE" ]] && { log_error "File not found."; exit 1; }
    PASS=0; FAIL=0
    while IFS= read -r entry; do
      [[ -z "$entry" || "$entry" =~ ^# ]] && continue
      if [[ "$entry" =~ ^https?:// ]]; then
        test_host "$entry" "" "http"
      elif [[ "$entry" =~ : ]]; then
        HOST=$(echo "$entry" | cut -d: -f1)
        PORT=$(echo "$entry" | cut -d: -f2)
        test_host "$HOST" "$PORT"
      else
        test_host "$entry"
      fi
    done < "$FILE"
    separator
    log_success "Test complete." ;;

  "Test a single host")
    HOST=$(prompt_input "Hostname or IP")
    test_host "$HOST" ;;

  "Test TCP port on host")
    HOST=$(prompt_input "Hostname or IP")
    PORT=$(prompt_input "Port number")
    test_host "$HOST" "$PORT" ;;

  "HTTP/HTTPS endpoint test")
    URL=$(prompt_input "URL (e.g. https://example.com/health)")
    test_host "$URL" "" "http"
    curl -sv "$URL" --max-time 10 2>&1 | grep -E "^[<>*]" | head -20 ;;

  "Traceroute to host")
    HOST=$(prompt_input "Hostname or IP")
    if command -v traceroute &>/dev/null; then
      traceroute -n "$HOST"
    elif command -v tracepath &>/dev/null; then
      tracepath -n "$HOST"
    else
      log_error "Neither traceroute nor tracepath found."
    fi ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
