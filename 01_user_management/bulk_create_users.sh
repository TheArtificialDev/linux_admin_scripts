#!/usr/bin/env bash
# =============================================================================
# bulk_create_users.sh — Create multiple users from a CSV file
# CSV format: username,full_name,groups,shell,password
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Bulk User Creation from CSV"

CSV_FILE="${1:-}"
if [[ -z "$CSV_FILE" ]]; then
  CSV_FILE=$(prompt_input "Path to CSV file")
fi

if [[ ! -f "$CSV_FILE" ]]; then
  log_error "CSV file not found: $CSV_FILE"
  exit 1
fi

log_info "Using CSV: $CSV_FILE"
echo -e "\n${DIM}Expected format: username,full_name,groups,shell,password${RESET}\n"

CREATED=0
SKIPPED=0
FAILED=0
LINENO_COUNTER=0

while IFS=',' read -r username full_name groups shell password; do
  (( LINENO_COUNTER++ ))

  # Skip header or blank lines
  [[ "$username" =~ ^#|^username$|^$ ]] && continue

  username=$(echo "$username" | tr -d '[:space:]')
  shell="${shell:-/bin/bash}"
  [[ ! -x "$shell" ]] && shell="/bin/bash"

  if id "$username" &>/dev/null; then
    log_warn "Line $LINENO_COUNTER: User '$username' already exists — skipped."
    (( SKIPPED++ )); continue
  fi

  if useradd -m -c "$full_name" -s "$shell" "$username" 2>/dev/null; then
    log_success "Created user: $username"
    (( CREATED++ ))
  else
    log_error "Line $LINENO_COUNTER: Failed to create user '$username'"
    (( FAILED++ )); continue
  fi

  if [[ -n "$password" && "$password" != "LOCK" ]]; then
    echo "$username:$password" | chpasswd
    chage -M 90 "$username"
  else
    passwd -l "$username"
    log_info "$username: account locked (no password provided)"
  fi

  if [[ -n "$groups" ]]; then
    IFS=';' read -ra GARR <<< "$groups"
    for grp in "${GARR[@]}"; do
      grp=$(echo "$grp" | tr -d '[:space:]')
      if getent group "$grp" &>/dev/null; then
        usermod -aG "$grp" "$username"
      else
        log_warn "Group '$grp' not found — skipped for $username"
      fi
    done
  fi

done < "$CSV_FILE"

separator
echo -e "  ${GREEN}Created : $CREATED${RESET}"
echo -e "  ${YELLOW}Skipped : $SKIPPED${RESET}"
echo -e "  ${RED}Failed  : $FAILED${RESET}"
separator

[[ $FAILED -gt 0 ]] && exit 1 || true
