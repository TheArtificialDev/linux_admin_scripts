#!/usr/bin/env bash
# =============================================================================
# zombie_cleaner.sh — Detect zombie processes and reap their parents
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Zombie Process Cleaner"

log_step "Scanning for zombie processes..."

ZOMBIES=$(ps aux 2>/dev/null | awk '$8 == "Z" {print $0}')

if [[ -z "$ZOMBIES" ]]; then
  log_success "No zombie processes found."
  exit 0
fi

ZOMBIE_COUNT=$(echo "$ZOMBIES" | wc -l)
log_warn "Found $ZOMBIE_COUNT zombie process(es):"
echo ""
printf "  ${BOLD}%-8s %-8s %-8s %s${RESET}\n" "USER" "PID" "PPID" "COMMAND"
separator

echo "$ZOMBIES" | while read -r line; do
  USER=$(echo "$line" | awk '{print $1}')
  PID=$(echo "$line" | awk '{print $2}')
  PPID=$(ps -o ppid= -p "$PID" 2>/dev/null | tr -d ' ')
  CMD=$(echo "$line" | awk '{print $11}')
  PARENT_CMD=$(ps -o comm= -p "$PPID" 2>/dev/null || echo "unknown")
  printf "  %-8s %-8s %-8s %s\n" "$USER" "$PID" "$PPID" "$CMD"
  printf "  ${DIM}Parent: PID $PPID ($PARENT_CMD)${RESET}\n"
done

separator

log_info "Zombies cannot be directly killed — their parent must reap them."
log_info "Options: send SIGCHLD to parent, or kill the parent to orphan-adopt via init."

echo ""
ACTION=$(menu "Action" \
  "Send SIGCHLD to all zombie parents (gentle)" \
  "Kill zombie parents (SIGTERM)" \
  "Kill zombie parents (SIGKILL — force)" \
  "Do nothing (report only)")

case "$ACTION" in
  "Send SIGCHLD to all zombie parents (gentle)")
    echo "$ZOMBIES" | while read -r line; do
      PID=$(echo "$line" | awk '{print $2}')
      PPID=$(ps -o ppid= -p "$PID" 2>/dev/null | tr -d ' ')
      [[ -n "$PPID" && "$PPID" != "1" ]] && kill -CHLD "$PPID" 2>/dev/null && log_info "SIGCHLD → $PPID"
    done ;;
  "Kill zombie parents (SIGTERM)")
    echo "$ZOMBIES" | while read -r line; do
      PID=$(echo "$line" | awk '{print $2}')
      PPID=$(ps -o ppid= -p "$PID" 2>/dev/null | tr -d ' ')
      [[ -n "$PPID" && "$PPID" != "1" ]] && kill -15 "$PPID" 2>/dev/null && log_warn "SIGTERM → $PPID"
    done ;;
  "Kill zombie parents (SIGKILL — force)")
    log_warn "This may kill important processes."
    confirm "Proceed?" "n" || exit 0
    echo "$ZOMBIES" | while read -r line; do
      PID=$(echo "$line" | awk '{print $2}')
      PPID=$(ps -o ppid= -p "$PID" 2>/dev/null | tr -d ' ')
      [[ -n "$PPID" && "$PPID" != "1" ]] && kill -9 "$PPID" 2>/dev/null && log_warn "SIGKILL → $PPID"
    done ;;
  "Do nothing (report only)") log_info "Report complete. No action taken." ;;
  exit) exit 0 ;;
esac

sleep 2
REMAINING=$(ps aux 2>/dev/null | awk '$8 == "Z"' | wc -l)
log_info "Remaining zombie processes: $REMAINING"
