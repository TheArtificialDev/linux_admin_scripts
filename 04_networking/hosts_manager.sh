#!/usr/bin/env bash
# =============================================================================
# hosts_manager.sh — Add, remove, list /etc/hosts entries safely
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
HOSTS_FILE="/etc/hosts"

log_header "/etc/hosts Manager"

ACTION=$(menu "Hosts Manager" \
  "List entries" \
  "Add entry" \
  "Remove entry" \
  "Block a domain (redirect to 0.0.0.0)" \
  "Unblock a domain" \
  "Search for entry" \
  "Flush DNS cache")

case "$ACTION" in
  "List entries")
    log_step "/etc/hosts entries"
    nl "$HOSTS_FILE" ;;

  "Add entry")
    IP=$(prompt_input "IP address")
    HOSTNAME=$(prompt_input "Hostname (e.g. myserver.local)")
    ALIAS=$(prompt_input "Alias (optional, leave blank)" "")
    if grep -qP "^\s*${IP}\s+${HOSTNAME}" "$HOSTS_FILE"; then
      log_warn "Entry already exists for $IP $HOSTNAME"
    else
      backup_file "$HOSTS_FILE"
      if [[ -n "$ALIAS" ]]; then
        echo "$IP $HOSTNAME $ALIAS" >> "$HOSTS_FILE"
      else
        echo "$IP $HOSTNAME" >> "$HOSTS_FILE"
      fi
      log_success "Added: $IP $HOSTNAME ${ALIAS}"
    fi ;;

  "Remove entry")
    nl "$HOSTS_FILE"
    PATTERN=$(prompt_input "Pattern/hostname to remove")
    backup_file "$HOSTS_FILE"
    LINES_BEFORE=$(wc -l < "$HOSTS_FILE")
    grep -v "$PATTERN" "$HOSTS_FILE" > /tmp/hosts_new
    mv /tmp/hosts_new "$HOSTS_FILE"
    LINES_AFTER=$(wc -l < "$HOSTS_FILE")
    REMOVED=$(( LINES_BEFORE - LINES_AFTER ))
    log_success "Removed $REMOVED line(s) matching '$PATTERN'." ;;

  "Block a domain (redirect to 0.0.0.0)")
    DOMAIN=$(prompt_input "Domain to block (e.g. ads.example.com)")
    if grep -qP "0\.0\.0\.0\s+$DOMAIN" "$HOSTS_FILE"; then
      log_warn "$DOMAIN already blocked."
    else
      backup_file "$HOSTS_FILE"
      echo "0.0.0.0 $DOMAIN" >> "$HOSTS_FILE"
      log_success "$DOMAIN blocked (→ 0.0.0.0)."
    fi ;;

  "Unblock a domain")
    DOMAIN=$(prompt_input "Domain to unblock")
    backup_file "$HOSTS_FILE"
    grep -v "0.0.0.0 $DOMAIN" "$HOSTS_FILE" > /tmp/hosts_new
    mv /tmp/hosts_new "$HOSTS_FILE"
    log_success "$DOMAIN unblocked." ;;

  "Search for entry")
    PATTERN=$(prompt_input "Search pattern")
    grep -n "$PATTERN" "$HOSTS_FILE" | sed 's/^/  /' || log_info "No matches." ;;

  "Flush DNS cache")
    if command -v systemd-resolve &>/dev/null; then
      systemd-resolve --flush-caches && log_success "systemd-resolved cache flushed."
    elif command -v nscd &>/dev/null; then
      service nscd restart && log_success "nscd cache flushed."
    else
      log_warn "No DNS cache service detected (systemd-resolved / nscd)."
    fi ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
