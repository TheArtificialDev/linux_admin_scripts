#!/usr/bin/env bash
# =============================================================================
# create_user.sh — Interactive Linux user creation
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Create Linux User"

# Gather information
USERNAME=$(prompt_input "Username")
require_var "Username" "$USERNAME"

if id "$USERNAME" &>/dev/null; then
  log_error "User '$USERNAME' already exists."
  exit 1
fi

FULL_NAME=$(prompt_input "Full name" "")
HOME_DIR=$(prompt_input "Home directory" "/home/$USERNAME")
SHELL=$(prompt_input "Login shell" "/bin/bash")

# Validate shell
if [[ ! -x "$SHELL" ]]; then
  log_warn "Shell '$SHELL' not found or not executable. Defaulting to /bin/bash."
  SHELL="/bin/bash"
fi

# Groups
EXTRA_GROUPS=$(prompt_input "Additional groups (comma-separated, leave blank for none)" "")

# Password
log_step "Set password"
PASSWORD=$(prompt_secret "Password (leave blank to lock account)")
LOCK_ACCOUNT=false
if [[ -z "$PASSWORD" ]]; then
  log_warn "No password provided — account will be locked."
  LOCK_ACCOUNT=true
fi

# Password expiry
EXPIRE_DAYS=$(prompt_input "Password expiry in days (0 = never)" "90")

# Confirm
log_step "Review"
echo -e "  Username    : ${BOLD}$USERNAME${RESET}"
echo -e "  Full name   : ${BOLD}${FULL_NAME:-<none>}${RESET}"
echo -e "  Home dir    : ${BOLD}$HOME_DIR${RESET}"
echo -e "  Shell       : ${BOLD}$SHELL${RESET}"
echo -e "  Groups      : ${BOLD}${EXTRA_GROUPS:-<none>}${RESET}"
echo -e "  Locked      : ${BOLD}$LOCK_ACCOUNT${RESET}"
echo -e "  Pwd expiry  : ${BOLD}${EXPIRE_DAYS}d${RESET}"

confirm "Create this user?" "y" || { log_info "Aborted."; exit 0; }

# Create user
log_step "Creating user"
USERADD_ARGS=(-m -d "$HOME_DIR" -s "$SHELL")
[[ -n "$FULL_NAME" ]] && USERADD_ARGS+=(-c "$FULL_NAME")
useradd "${USERADD_ARGS[@]}" "$USERNAME"
log_success "User '$USERNAME' created."

# Set password or lock
if [[ "$LOCK_ACCOUNT" == true ]]; then
  passwd -l "$USERNAME"
  log_info "Account locked."
else
  echo "$USERNAME:$PASSWORD" | chpasswd
  log_success "Password set."
fi

# Add to extra groups
if [[ -n "$EXTRA_GROUPS" ]]; then
  IFS=',' read -ra GROUPS_ARR <<< "$EXTRA_GROUPS"
  for grp in "${GROUPS_ARR[@]}"; do
    grp=$(echo "$grp" | tr -d '[:space:]')
    if getent group "$grp" &>/dev/null; then
      usermod -aG "$grp" "$USERNAME"
      log_success "Added to group: $grp"
    else
      log_warn "Group '$grp' does not exist — skipped."
    fi
  done
fi

# Password expiry
if [[ "$EXPIRE_DAYS" -gt 0 ]]; then
  chage -M "$EXPIRE_DAYS" "$USERNAME"
  log_success "Password expiry set to ${EXPIRE_DAYS} days."
fi

# Verify
log_step "Verification"
id "$USERNAME"
getent passwd "$USERNAME"

log_success "User '$USERNAME' created successfully."
