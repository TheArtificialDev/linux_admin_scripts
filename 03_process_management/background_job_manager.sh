#!/usr/bin/env bash
# =============================================================================
# background_job_manager.sh — Launch, list, and manage background jobs
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

JOB_DIR="/var/lib/bg_jobs"
LOG_DIR="/var/log/bg_jobs"
mkdir -p "$JOB_DIR" "$LOG_DIR"

log_header "Background Job Manager"

ACTION=$(menu "Background Job Manager" \
  "Launch a background job" \
  "List all background jobs" \
  "Show job output / log" \
  "Check if job is running" \
  "Kill a background job" \
  "Clean up finished jobs")

case "$ACTION" in
  "Launch a background job")
    JOB_NAME=$(prompt_input "Job name (alphanumeric, used for log file)")
    JOB_CMD=$(prompt_input "Command to run")
    JOB_LOG="$LOG_DIR/${JOB_NAME}_$(date +%Y%m%d_%H%M%S).log"
    PID_FILE="$JOB_DIR/${JOB_NAME}.pid"

    nohup bash -c "$JOB_CMD" > "$JOB_LOG" 2>&1 &
    JOB_PID=$!
    echo "$JOB_PID" > "$PID_FILE"
    echo "$(date '+%Y-%m-%d %H:%M:%S') | $JOB_NAME | PID=$JOB_PID | CMD=$JOB_CMD | LOG=$JOB_LOG" >> "$JOB_DIR/registry.log"
    log_success "Job '$JOB_NAME' launched (PID $JOB_PID)"
    log_info "Output: $JOB_LOG" ;;

  "List all background jobs")
    log_step "Background job registry"
    if [[ ! -f "$JOB_DIR/registry.log" ]]; then log_warn "No jobs registered."; exit 0; fi
    printf "  ${BOLD}%-20s %-8s %-8s %s${RESET}\n" "NAME" "PID" "STATUS" "COMMAND"
    separator
    for pid_file in "$JOB_DIR"/*.pid; do
      [[ -f "$pid_file" ]] || continue
      NAME=$(basename "$pid_file" .pid)
      PID=$(cat "$pid_file")
      if kill -0 "$PID" 2>/dev/null; then STATUS="${GREEN}RUNNING${RESET}"
      else                                STATUS="${RED}STOPPED${RESET}"; fi
      CMD=$(grep "| $NAME |" "$JOB_DIR/registry.log" 2>/dev/null | tail -1 | grep -oP 'CMD=\K.*?(?= |$)' || echo "unknown")
      printf "  %-20s %-8s ${STATUS} %s\n" "$NAME" "$PID" "$CMD"
    done ;;

  "Show job output / log")
    JOB_NAME=$(prompt_input "Job name")
    LOGFILE=$(ls -t "$LOG_DIR/${JOB_NAME}"_*.log 2>/dev/null | head -1)
    [[ -z "$LOGFILE" ]] && { log_error "No log found for '$JOB_NAME'"; exit 1; }
    log_info "Tailing: $LOGFILE"
    tail -f "$LOGFILE" ;;

  "Check if job is running")
    JOB_NAME=$(prompt_input "Job name")
    PID_FILE="$JOB_DIR/${JOB_NAME}.pid"
    [[ ! -f "$PID_FILE" ]] && { log_error "No PID file for '$JOB_NAME'"; exit 1; }
    PID=$(cat "$PID_FILE")
    if kill -0 "$PID" 2>/dev/null; then
      log_success "$JOB_NAME is RUNNING (PID $PID)"
    else
      log_warn "$JOB_NAME is NOT running (last PID was $PID)"
    fi ;;

  "Kill a background job")
    JOB_NAME=$(prompt_input "Job name to kill")
    PID_FILE="$JOB_DIR/${JOB_NAME}.pid"
    [[ ! -f "$PID_FILE" ]] && { log_error "No PID file for '$JOB_NAME'"; exit 1; }
    PID=$(cat "$PID_FILE")
    kill -15 "$PID" 2>/dev/null && log_success "SIGTERM sent to $JOB_NAME (PID $PID)" || log_warn "Process may already be dead."
    rm -f "$PID_FILE" ;;

  "Clean up finished jobs")
    for pid_file in "$JOB_DIR"/*.pid; do
      [[ -f "$pid_file" ]] || continue
      PID=$(cat "$pid_file")
      if ! kill -0 "$PID" 2>/dev/null; then
        NAME=$(basename "$pid_file" .pid)
        rm -f "$pid_file"
        log_info "Removed stale PID file: $NAME"
      fi
    done
    log_success "Cleanup complete." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
