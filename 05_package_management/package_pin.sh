#!/usr/bin/env bash
# =============================================================================
# package_pin.sh — Hold/pin packages at specific versions (apt/yum/dnf)
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
detect_distro

log_header "Package Pin / Hold Manager"

ACTION=$(menu "Package Pin Manager" \
  "Pin/hold a package (prevent updates)" \
  "Unpin/unhold a package" \
  "List all held/pinned packages" \
  "Pin to specific version")

case "$ACTION" in
  "Pin/hold a package (prevent updates)")
    PKG=$(prompt_input "Package name to hold")
    case "$PKG_MGR" in
      apt)
        apt-mark hold "$PKG"
        log_success "Package '$PKG' held (will not be upgraded)." ;;
      dnf)
        dnf install -y 'dnf-plugin-versionlock' 2>/dev/null || true
        dnf versionlock add "$PKG"
        log_success "Package '$PKG' version-locked." ;;
      yum)
        yum install -y yum-plugin-versionlock 2>/dev/null || true
        yum versionlock add "$PKG"
        log_success "Package '$PKG' version-locked." ;;
    esac ;;

  "Unpin/unhold a package")
    PKG=$(prompt_input "Package name to unhold")
    case "$PKG_MGR" in
      apt)    apt-mark unhold "$PKG" && log_success "Package '$PKG' unpinned." ;;
      dnf)    dnf versionlock delete "$PKG" && log_success "Versionlock removed for '$PKG'." ;;
      yum)    yum versionlock delete "$PKG" && log_success "Versionlock removed for '$PKG'." ;;
    esac ;;

  "List all held/pinned packages")
    case "$PKG_MGR" in
      apt)
        log_step "Held packages (apt-mark)"
        apt-mark showhold | sed 's/^/  /'
        log_step "APT preferences pins"
        [[ -d /etc/apt/preferences.d ]] && cat /etc/apt/preferences.d/* 2>/dev/null | grep -E "^Package:|^Pin:" | sed 's/^/  /' ;;
      dnf|yum)
        dnf versionlock list 2>/dev/null || yum versionlock list 2>/dev/null | sed 's/^/  /' ;;
    esac ;;

  "Pin to specific version")
    PKG=$(prompt_input "Package name")
    # Show available versions
    case "$PKG_MGR" in
      apt)
        apt-cache showpkg "$PKG" 2>/dev/null | grep "Versions:" -A20 | head -15 | sed 's/^/  /'
        VERSION=$(prompt_input "Version to pin (e.g. 2.3.1-1)")
        cat > "/etc/apt/preferences.d/pin_${PKG}" <<EOF
Package: $PKG
Pin: version $VERSION
Pin-Priority: 1001
EOF
        log_success "Package '$PKG' pinned to version $VERSION."
        apt-get install "$PKG=$VERSION" -y ;;
      dnf|yum)
        dnf list --showduplicates "$PKG" 2>/dev/null | head -20 | sed 's/^/  /'
        VERSION=$(prompt_input "Version string (e.g. 1.2.3-1.el8)")
        dnf install -y "${PKG}-${VERSION}" 2>/dev/null || yum install -y "${PKG}-${VERSION}"
        dnf versionlock add "$PKG-$VERSION" 2>/dev/null || yum versionlock add "$PKG-$VERSION"
        log_success "Package '$PKG' installed and locked to $VERSION." ;;
    esac ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
