#!/usr/bin/env bash
# =============================================================================
# resource_limiter.sh — Set cgroup CPU and memory limits for a process
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Resource Limiter (cgroups)"

# Detect cgroup version
if [[ -f /sys/fs/cgroup/cgroup.controllers ]]; then
  CGROUP_VERSION=2
  CGROUP_BASE="/sys/fs/cgroup"
  log_info "Using cgroups v2"
else
  CGROUP_VERSION=1
  CGROUP_BASE="/sys/fs/cgroup"
  log_info "Using cgroups v1"
fi

ACTION=$(menu "Resource Limiter" \
  "Create cgroup and limit a process" \
  "Run a command with resource limits (systemd-run)" \
  "Show cgroup stats for a PID" \
  "List all custom cgroups")

case "$ACTION" in
  "Create cgroup and limit a process")
    CGROUP_NAME=$(prompt_input "cgroup name" "myjob")
    PID=$(prompt_input "PID to add to cgroup")
    if ! kill -0 "$PID" 2>/dev/null; then log_error "PID $PID not found."; exit 1; fi

    CPU_QUOTA=$(prompt_input "CPU quota % (e.g. 50 for 50% of one core, 0=unlimited)" "50")
    MEM_LIMIT=$(prompt_input "Memory limit (e.g. 512M, 0=unlimited)" "512M")

    if [[ "$CGROUP_VERSION" -eq 2 ]]; then
      CGROUP_PATH="$CGROUP_BASE/$CGROUP_NAME"
      mkdir -p "$CGROUP_PATH"
      echo "$PID" > "$CGROUP_PATH/cgroup.procs"

      if [[ "$CPU_QUOTA" -gt 0 ]]; then
        PERIOD=100000
        QUOTA=$(( CPU_QUOTA * PERIOD / 100 ))
        echo "$QUOTA $PERIOD" > "$CGROUP_PATH/cpu.max"
        log_success "CPU limited to ${CPU_QUOTA}%"
      fi

      if [[ "$MEM_LIMIT" != "0" ]]; then
        # Convert human to bytes
        MEM_BYTES=$(numfmt --from=iec "$MEM_LIMIT" 2>/dev/null || echo "$MEM_LIMIT")
        echo "$MEM_BYTES" > "$CGROUP_PATH/memory.max"
        log_success "Memory limited to $MEM_LIMIT"
      fi
    else
      # cgroups v1
      for subsys in cpu memory; do
        CPATH="$CGROUP_BASE/$subsys/$CGROUP_NAME"
        mkdir -p "$CPATH"
        echo "$PID" > "$CPATH/tasks"
      done

      if [[ "$CPU_QUOTA" -gt 0 ]]; then
        PERIOD=100000
        QUOTA=$(( CPU_QUOTA * PERIOD / 100 ))
        echo "$PERIOD" > "$CGROUP_BASE/cpu/$CGROUP_NAME/cpu.cfs_period_us"
        echo "$QUOTA"  > "$CGROUP_BASE/cpu/$CGROUP_NAME/cpu.cfs_quota_us"
        log_success "CPU limited to ${CPU_QUOTA}%"
      fi

      if [[ "$MEM_LIMIT" != "0" ]]; then
        MEM_BYTES=$(numfmt --from=iec "$MEM_LIMIT" 2>/dev/null || echo "$MEM_LIMIT")
        echo "$MEM_BYTES" > "$CGROUP_BASE/memory/$CGROUP_NAME/memory.limit_in_bytes"
        log_success "Memory limited to $MEM_LIMIT"
      fi
    fi
    log_success "Process $PID added to cgroup '$CGROUP_NAME'."
    ;;

  "Run a command with resource limits (systemd-run)")
    check_deps systemd-run
    CMD=$(prompt_input "Command to run")
    CPU_QUOTA=$(prompt_input "CPU quota % (e.g. 50)" "50")
    MEM_LIMIT=$(prompt_input "Memory limit (e.g. 256M)" "256M")
    log_info "Running: $CMD"
    systemd-run --scope -p CPUQuota="${CPU_QUOTA}%" -p MemoryMax="$MEM_LIMIT" \
      --unit="limited_$$" -- bash -c "$CMD"
    ;;

  "Show cgroup stats for a PID")
    PID=$(prompt_input "PID")
    cat /proc/"$PID"/cgroup 2>/dev/null || log_error "Cannot read cgroup for PID $PID"
    ;;

  "List all custom cgroups")
    if [[ "$CGROUP_VERSION" -eq 2 ]]; then
      find "$CGROUP_BASE" -maxdepth 2 -name cgroup.procs | while read -r f; do
        echo -e "\n${BOLD}$(dirname "$f")${RESET}:"
        cat "$f" | while read -r pid; do
          ps -p "$pid" -o pid=,comm= 2>/dev/null | sed 's/^/  /'
        done
      done
    else
      ls "$CGROUP_BASE/cpu/" 2>/dev/null | grep -v '^cpuacct' | sed 's/^/  /'
    fi ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
