#!/usr/bin/env bash
# =============================================================================
# symlink_manager.sh — Create, list, verify, and repair broken symlinks
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Symlink Manager"

ACTION=$(menu "Symlink Manager" \
  "Create symlink" \
  "List all symlinks in directory" \
  "Find broken symlinks" \
  "Remove broken symlinks" \
  "Show symlink target")

case "$ACTION" in
  "Create symlink")
    TARGET=$(prompt_input "Target (what to link to)")
    LINK=$(prompt_input "Link name (new symlink path)")
    [[ ! -e "$TARGET" ]] && log_warn "Target does not exist: $TARGET"
    if [[ -L "$LINK" ]]; then
      log_warn "Symlink already exists: $LINK → $(readlink "$LINK")"
      confirm "Overwrite?" "n" || exit 0
      rm -f "$LINK"
    fi
    ln -s "$TARGET" "$LINK"
    log_success "Created: $LINK → $TARGET" ;;

  "List all symlinks in directory")
    DIR=$(prompt_input "Directory to search" ".")
    DEPTH=$(prompt_input "Max depth" "5")
    find "$DIR" -maxdepth "$DEPTH" -type l 2>/dev/null | while read -r link; do
      target=$(readlink -f "$link" 2>/dev/null || echo "BROKEN")
      if [[ "$target" == "BROKEN" ]] || [[ ! -e "$target" ]]; then
        printf "  ${RED}BROKEN${RESET}  %-40s → %s\n" "$link" "$(readlink "$link")"
      else
        printf "  ${GREEN}OK    ${RESET}  %-40s → %s\n" "$link" "$target"
      fi
    done ;;

  "Find broken symlinks")
    DIR=$(prompt_input "Directory to search" "/")
    log_step "Searching for broken symlinks in $DIR..."
    spinner_start "Scanning..."
    BROKEN=$(find "$DIR" -xdev -type l ! -exec test -e {} \; -print 2>/dev/null)
    spinner_stop
    if [[ -z "$BROKEN" ]]; then
      log_success "No broken symlinks found."
    else
      echo "$BROKEN" | while read -r link; do
        echo -e "  ${RED}BROKEN${RESET}  $link  →  ${DIM}$(readlink "$link")${RESET}"
      done
    fi ;;

  "Remove broken symlinks")
    DIR=$(prompt_input "Directory to clean" ".")
    spinner_start "Scanning..."
    mapfile -t BROKEN < <(find "$DIR" -xdev -type l ! -exec test -e {} \; -print 2>/dev/null)
    spinner_stop
    if [[ ${#BROKEN[@]} -eq 0 ]]; then
      log_success "No broken symlinks found."; exit 0
    fi
    echo -e "\n${BOLD}Broken symlinks to remove:${RESET}"
    printf '  %s\n' "${BROKEN[@]}"
    confirm "Remove ${#BROKEN[@]} broken symlink(s)?" "n" || exit 0
    for link in "${BROKEN[@]}"; do rm -f "$link"; done
    log_success "${#BROKEN[@]} broken symlink(s) removed." ;;

  "Show symlink target")
    LINK=$(prompt_input "Symlink path")
    if [[ -L "$LINK" ]]; then
      echo -e "  $LINK → $(readlink -f "$LINK")"
    else
      log_error "Not a symlink: $LINK"
    fi ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
