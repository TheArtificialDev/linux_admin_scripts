#!/usr/bin/env bash
# =============================================================================
# group_manager.sh — Create, delete, and manage group memberships
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Group Manager"

ACTION=$(menu "Group Manager" \
  "List all groups" \
  "Create group" \
  "Delete group" \
  "Add user to group" \
  "Remove user from group" \
  "Show group members" \
  "Show user's groups")

case "$ACTION" in
  "List all groups")
    log_step "All groups"
    getent group | sort -t: -k1 | awk -F: '{printf "  %-20s GID:%-6s Members: %s\n", $1, $3, $4}'
    ;;

  "Create group")
    GNAME=$(prompt_input "New group name")
    require_var "Group name" "$GNAME"
    if getent group "$GNAME" &>/dev/null; then
      log_warn "Group '$GNAME' already exists."
    else
      GID_OPT=$(prompt_input "Specific GID (leave blank for auto)" "")
      [[ -n "$GID_OPT" ]] && groupadd -g "$GID_OPT" "$GNAME" || groupadd "$GNAME"
      log_success "Group '$GNAME' created (GID: $(getent group "$GNAME" | cut -d: -f3))."
    fi
    ;;

  "Delete group")
    GNAME=$(prompt_input "Group name to delete")
    if ! getent group "$GNAME" &>/dev/null; then log_error "Group not found."; exit 1; fi
    MEMBERS=$(getent group "$GNAME" | cut -d: -f4)
    [[ -n "$MEMBERS" ]] && log_warn "Group has members: $MEMBERS"
    confirm "Delete group '$GNAME'?" "n" || exit 0
    groupdel "$GNAME"
    log_success "Group '$GNAME' deleted."
    ;;

  "Add user to group")
    USERNAME=$(prompt_input "Username")
    GNAME=$(prompt_input "Group name")
    if ! id "$USERNAME" &>/dev/null; then log_error "User not found."; exit 1; fi
    if ! getent group "$GNAME" &>/dev/null; then log_error "Group not found."; exit 1; fi
    usermod -aG "$GNAME" "$USERNAME"
    log_success "User '$USERNAME' added to group '$GNAME'."
    ;;

  "Remove user from group")
    USERNAME=$(prompt_input "Username")
    GNAME=$(prompt_input "Group name")
    if ! id "$USERNAME" &>/dev/null; then log_error "User not found."; exit 1; fi
    gpasswd -d "$USERNAME" "$GNAME"
    log_success "User '$USERNAME' removed from group '$GNAME'."
    ;;

  "Show group members")
    GNAME=$(prompt_input "Group name")
    if ! getent group "$GNAME" &>/dev/null; then log_error "Group not found."; exit 1; fi
    echo -e "\n${BOLD}Members of '$GNAME':${RESET}"
    getent group "$GNAME" | cut -d: -f4 | tr ',' '\n' | sed 's/^/  /'
    ;;

  "Show user's groups")
    USERNAME=$(prompt_input "Username")
    if ! id "$USERNAME" &>/dev/null; then log_error "User not found."; exit 1; fi
    echo -e "\n${BOLD}Groups for '$USERNAME':${RESET}"
    id "$USERNAME"
    groups "$USERNAME"
    ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
