#!/usr/bin/env bash
# =============================================================================
# bulk_install.sh — Install packages from a manifest file
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
detect_distro

log_header "Bulk Package Install"

MANIFEST="${1:-}"
if [[ -z "$MANIFEST" ]]; then
  MANIFEST=$(prompt_input "Path to package manifest file")
fi
[[ ! -f "$MANIFEST" ]] && { log_error "Manifest file not found: $MANIFEST"; exit 1; }

log_info "Manifest  : $MANIFEST"
log_info "Distro    : $DISTRO_NAME"
log_info "Pkg mgr   : $PKG_MGR"

# Filter comments and blanks, collect packages
PACKAGES=()
while IFS= read -r line; do
  [[ "$line" =~ ^#|^$ ]] && continue
  # Strip inline comments
  pkg=$(echo "$line" | sed 's/#.*//' | tr -d '[:space:]')
  [[ -n "$pkg" ]] && PACKAGES+=("$pkg")
done < "$MANIFEST"

TOTAL=${#PACKAGES[@]}
if [[ "$TOTAL" -eq 0 ]]; then
  log_warn "No packages found in manifest."; exit 0
fi

log_step "Packages to install ($TOTAL)"
printf '  %s\n' "${PACKAGES[@]}" | column

confirm "Install $TOTAL package(s)?" "y" || exit 0

# Refresh repos
case "$PKG_MGR" in
  apt) apt-get update -qq ;;
esac

INSTALLED=0; FAILED=0; ALREADY=0

for pkg in "${PACKAGES[@]}"; do
  # Check if already installed
  ALREADY_INSTALLED=false
  case "$PKG_MGR" in
    apt)    dpkg -s "$pkg" &>/dev/null && ALREADY_INSTALLED=true ;;
    dnf|yum) rpm -q "$pkg" &>/dev/null && ALREADY_INSTALLED=true ;;
  esac

  if [[ "$ALREADY_INSTALLED" == true ]]; then
    echo -e "  ${DIM}[SKIP]${RESET}  $pkg (already installed)"
    (( ALREADY++ ))
    continue
  fi

  printf "  ${CYAN}[INSTALLING]${RESET}  %-30s..." "$pkg"
  if $PKG_INSTALL "$pkg" &>/tmp/pkg_install_$$.log 2>&1; then
    echo -e " ${GREEN}OK${RESET}"
    (( INSTALLED++ ))
  else
    echo -e " ${RED}FAILED${RESET}"
    cat /tmp/pkg_install_$$.log | tail -3 | sed 's/^/    /'
    (( FAILED++ ))
  fi
  rm -f /tmp/pkg_install_$$.log
done

separator
echo -e "  ${GREEN}Installed${RESET} : $INSTALLED"
echo -e "  ${DIM}Skipped${RESET}   : $ALREADY (already installed)"
echo -e "  ${RED}Failed${RESET}    : $FAILED"

[[ "$FAILED" -gt 0 ]] && exit 1 || log_success "All packages processed."
