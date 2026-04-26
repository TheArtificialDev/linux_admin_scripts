#!/usr/bin/env bash
# =============================================================================
# rpm_deb_inspector.sh — Inspect package contents, dependencies, changelogs
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

detect_distro

log_header "Package Inspector"

PKG_OR_FILE=$(prompt_input "Package name or path to .deb/.rpm file")
IS_FILE=false
[[ -f "$PKG_OR_FILE" ]] && IS_FILE=true

ACTION=$(menu "Inspect" \
  "Show package info / metadata" \
  "List files installed by package" \
  "Show dependencies" \
  "Show reverse dependencies (what depends on it)" \
  "Show changelog" \
  "Show scripts (pre/post install)")

case "$ACTION" in
  "Show package info / metadata")
    if [[ "$IS_FILE" == true ]]; then
      case "${PKG_OR_FILE##*.}" in
        deb) dpkg -I "$PKG_OR_FILE" ;;
        rpm) rpm -qip "$PKG_OR_FILE" ;;
      esac
    else
      case "$PKG_MGR" in
        apt) apt-cache show "$PKG_OR_FILE" 2>/dev/null || dpkg -s "$PKG_OR_FILE" ;;
        dnf|yum) rpm -qi "$PKG_OR_FILE" ;;
      esac
    fi ;;

  "List files installed by package")
    if [[ "$IS_FILE" == true ]]; then
      case "${PKG_OR_FILE##*.}" in
        deb) dpkg -c "$PKG_OR_FILE" | awk '{print $6}' ;;
        rpm) rpm -qlp "$PKG_OR_FILE" ;;
      esac
    else
      case "$PKG_MGR" in
        apt)    dpkg -L "$PKG_OR_FILE" ;;
        dnf|yum) rpm -ql "$PKG_OR_FILE" ;;
      esac
    fi ;;

  "Show dependencies")
    if [[ "$IS_FILE" == true ]]; then
      case "${PKG_OR_FILE##*.}" in
        deb) dpkg -I "$PKG_OR_FILE" | grep -i "depends" ;;
        rpm) rpm -qpR "$PKG_OR_FILE" ;;
      esac
    else
      case "$PKG_MGR" in
        apt)    apt-cache depends "$PKG_OR_FILE" ;;
        dnf|yum) rpm -qR "$PKG_OR_FILE" ;;
      esac
    fi ;;

  "Show reverse dependencies (what depends on it)")
    case "$PKG_MGR" in
      apt)    apt-cache rdepends "$PKG_OR_FILE" ;;
      dnf|yum) rpm -q --whatrequires "$PKG_OR_FILE" 2>/dev/null || \
                dnf repoquery --whatrequires "$PKG_OR_FILE" 2>/dev/null ;;
    esac ;;

  "Show changelog")
    case "$PKG_MGR" in
      apt)    apt-get changelog "$PKG_OR_FILE" 2>/dev/null | head -100 ;;
      dnf|yum) rpm -q --changelog "$PKG_OR_FILE" | head -100 ;;
    esac ;;

  "Show scripts (pre/post install)")
    case "$PKG_MGR" in
      apt)    dpkg -I "$PKG_OR_FILE" 2>/dev/null || \
                cat "/var/lib/dpkg/info/${PKG_OR_FILE}.preinst" 2>/dev/null
               cat "/var/lib/dpkg/info/${PKG_OR_FILE}.postinst" 2>/dev/null || true ;;
      dnf|yum) rpm -q --scripts "$PKG_OR_FILE" ;;
    esac ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
