#!/usr/bin/env bash
# =============================================================================
# two_factor_ssh.sh — Configure Google Authenticator TOTP for SSH
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Two-Factor Authentication for SSH (TOTP)"

log_info "This sets up Google Authenticator PAM for SSH two-factor authentication."

ACTION=$(menu "2FA SSH Setup" \
  "Install and configure for a user" \
  "Enable 2FA in PAM + sshd_config" \
  "Disable 2FA" \
  "Show QR code for a user" \
  "Test PAM configuration")

case "$ACTION" in
  "Install and configure for a user")
    detect_distro
    if ! command -v google-authenticator &>/dev/null; then
      log_info "Installing Google Authenticator..."
      [[ "$PKG_MGR" == "apt" ]] && \
        apt-get install -y libpam-google-authenticator || \
        $PKG_INSTALL google-authenticator-libpam
    fi

    TARGET_USER=$(prompt_input "Username to configure 2FA for" "$(whoami)")
    HOME_DIR=$(getent passwd "$TARGET_USER" | cut -d: -f6)

    if [[ "$TARGET_USER" == "root" ]]; then
      google-authenticator -t -d -f -r 3 -R 30 -w 3
    else
      su - "$TARGET_USER" -c "google-authenticator -t -d -f -r 3 -R 30 -w 3"
    fi

    log_success "TOTP configured for $TARGET_USER"
    log_info "Scan the QR code above with Google Authenticator, Authy, or any TOTP app." ;;

  "Enable 2FA in PAM + sshd_config")
    PAM_FILE="/etc/pam.d/sshd"
    backup_file "$PAM_FILE"
    # Add TOTP module if not already there
    if ! grep -q "google_authenticator" "$PAM_FILE"; then
      sed -i '1i auth required pam_google_authenticator.so nullok' "$PAM_FILE"
      log_success "Google Authenticator PAM module added to $PAM_FILE"
    fi

    # Update sshd_config
    SSHD_CONF="/etc/ssh/sshd_config"
    backup_file "$SSHD_CONF"
    sed -i 's/^ChallengeResponseAuthentication.*/ChallengeResponseAuthentication yes/' "$SSHD_CONF"
    grep -q "ChallengeResponseAuthentication" "$SSHD_CONF" || \
      echo "ChallengeResponseAuthentication yes" >> "$SSHD_CONF"
    sed -i 's/^AuthenticationMethods.*//' "$SSHD_CONF"
    echo "AuthenticationMethods publickey,keyboard-interactive" >> "$SSHD_CONF"

    sshd -t && systemctl restart sshd && \
      log_success "2FA enabled. Users need: SSH key + TOTP code" || \
      { log_error "sshd config error. Restoring backup."; cp "${SSHD_CONF}.bak."* "$SSHD_CONF"; } ;;

  "Disable 2FA")
    PAM_FILE="/etc/pam.d/sshd"
    backup_file "$PAM_FILE"
    sed -i '/google_authenticator/d' "$PAM_FILE"
    SSHD_CONF="/etc/ssh/sshd_config"
    backup_file "$SSHD_CONF"
    sed -i '/AuthenticationMethods/d' "$SSHD_CONF"
    sed -i 's/ChallengeResponseAuthentication yes/ChallengeResponseAuthentication no/' "$SSHD_CONF"
    systemctl restart sshd
    log_success "2FA disabled. PAM and sshd_config restored." ;;

  "Show QR code for a user")
    TARGET_USER=$(prompt_input "Username")
    HOME_DIR=$(getent passwd "$TARGET_USER" | cut -d: -f6)
    SECRET_FILE="$HOME_DIR/.google_authenticator"
    [[ ! -f "$SECRET_FILE" ]] && { log_error "No 2FA configured for $TARGET_USER"; exit 1; }
    SECRET=$(head -1 "$SECRET_FILE")
    LABEL="$(whoami)@$(hostname)"
    URI="otpauth://totp/${LABEL}?secret=${SECRET}&issuer=Linux"
    log_info "TOTP URI: $URI"
    # If qrencode available, show QR
    if command -v qrencode &>/dev/null; then
      qrencode -t ANSI "$URI"
    else
      log_info "Install 'qrencode' to display QR code in terminal."
    fi ;;

  "Test PAM configuration")
    pamtester sshd "$(whoami)" authenticate 2>/dev/null && \
      log_success "PAM authentication test passed." || \
      log_error "PAM authentication test failed." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
