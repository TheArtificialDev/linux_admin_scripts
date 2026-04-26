#!/usr/bin/env bash
# =============================================================================
# ssh_key_deploy.sh — Generate or deploy SSH keys for a user
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "SSH Key Deploy"

ACTION=$(menu "SSH Key Manager" \
  "Generate new SSH key pair" \
  "Deploy public key to a user's authorized_keys" \
  "Deploy public key to a remote host" \
  "Show authorized keys for a user" \
  "Remove a key from authorized_keys")

case "$ACTION" in
  "Generate new SSH key pair")
    KEY_USER=$(prompt_input "For which user?" "$(whoami)")
    KEY_TYPE=$(prompt_input "Key type (ed25519/rsa/ecdsa)" "ed25519")
    HOME_DIR=$(eval echo "~$KEY_USER")
    KEY_PATH="$HOME_DIR/.ssh/id_${KEY_TYPE}"
    COMMENT=$(prompt_input "Key comment" "$KEY_USER@$(hostname)")

    if [[ -f "$KEY_PATH" ]]; then
      log_warn "Key already exists: $KEY_PATH"
      confirm "Overwrite existing key?" "n" || exit 0
      OVERWRITE="-f"
    else
      OVERWRITE=""
    fi

    mkdir -p "$HOME_DIR/.ssh"
    chmod 700 "$HOME_DIR/.ssh"
    chown "$KEY_USER:$(id -gn "$KEY_USER")" "$HOME_DIR/.ssh"

    if [[ "$KEY_TYPE" == "rsa" ]]; then
      ssh-keygen -t rsa -b 4096 -C "$COMMENT" -f "$KEY_PATH" $OVERWRITE
    else
      ssh-keygen -t "$KEY_TYPE" -C "$COMMENT" -f "$KEY_PATH" $OVERWRITE
    fi

    chown "$KEY_USER:$(id -gn "$KEY_USER")" "$KEY_PATH" "${KEY_PATH}.pub"
    chmod 600 "$KEY_PATH"

    log_success "Key pair generated:"
    echo -e "  Private: ${BOLD}$KEY_PATH${RESET}"
    echo -e "  Public : ${BOLD}${KEY_PATH}.pub${RESET}"
    echo -e "\nPublic key:"
    cat "${KEY_PATH}.pub"
    ;;

  "Deploy public key to a user's authorized_keys")
    KEY_USER=$(prompt_input "Target user")
    PUBKEY=$(prompt_input "Public key (paste key or path to .pub file)")

    if [[ -f "$PUBKEY" ]]; then
      PUBKEY=$(cat "$PUBKEY")
    fi

    HOME_DIR=$(getent passwd "$KEY_USER" | cut -d: -f6)
    AUTH_KEYS="$HOME_DIR/.ssh/authorized_keys"

    mkdir -p "$HOME_DIR/.ssh"
    chmod 700 "$HOME_DIR/.ssh"

    # Check for duplicate
    if grep -qF "$PUBKEY" "$AUTH_KEYS" 2>/dev/null; then
      log_warn "Key already present in $AUTH_KEYS"
    else
      echo "$PUBKEY" >> "$AUTH_KEYS"
      log_success "Key added to $AUTH_KEYS"
    fi

    chmod 600 "$AUTH_KEYS"
    chown -R "$KEY_USER:$(id -gn "$KEY_USER")" "$HOME_DIR/.ssh"
    ;;

  "Deploy public key to a remote host")
    REMOTE_USER=$(prompt_input "Remote user")
    REMOTE_HOST=$(prompt_input "Remote host")
    LOCAL_PUBKEY=$(prompt_input "Path to local public key" "$HOME/.ssh/id_ed25519.pub")
    [[ ! -f "$LOCAL_PUBKEY" ]] && { log_error "File not found: $LOCAL_PUBKEY"; exit 1; }
    ssh-copy-id -i "$LOCAL_PUBKEY" "${REMOTE_USER}@${REMOTE_HOST}"
    log_success "Public key deployed to ${REMOTE_USER}@${REMOTE_HOST}"
    ;;

  "Show authorized keys for a user")
    KEY_USER=$(prompt_input "Username")
    HOME_DIR=$(getent passwd "$KEY_USER" | cut -d: -f6)
    AUTH_KEYS="$HOME_DIR/.ssh/authorized_keys"
    if [[ -f "$AUTH_KEYS" ]]; then
      log_step "Authorized keys for $KEY_USER"
      nl "$AUTH_KEYS"
    else
      log_warn "No authorized_keys file found for $KEY_USER"
    fi
    ;;

  "Remove a key from authorized_keys")
    KEY_USER=$(prompt_input "Username")
    HOME_DIR=$(getent passwd "$KEY_USER" | cut -d: -f6)
    AUTH_KEYS="$HOME_DIR/.ssh/authorized_keys"
    [[ ! -f "$AUTH_KEYS" ]] && { log_warn "No authorized_keys found."; exit 0; }

    log_step "Existing keys"
    nl "$AUTH_KEYS"
    LINE_NO=$(prompt_input "Line number to remove")
    backup_file "$AUTH_KEYS"
    sed -i "${LINE_NO}d" "$AUTH_KEYS"
    log_success "Key on line $LINE_NO removed."
    ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
