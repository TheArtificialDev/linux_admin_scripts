#!/usr/bin/env bash
# =============================================================================
# systemd_unit_creator.sh — Interactively create a new systemd unit file
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Systemd Unit Creator"

UNIT_TYPE=$(menu "Unit type" "Service" "Timer" "Path" "Socket")

case "$UNIT_TYPE" in
  "Service")
    UNIT_NAME=$(prompt_input "Service name (no .service extension)")
    DESCRIPTION=$(prompt_input "Description")
    EXEC_START=$(prompt_input "ExecStart (full command path)")
    USER_RUN=$(prompt_input "Run as user" "root")
    RESTART_POLICY=$(prompt_input "Restart policy (no/on-failure/always)" "on-failure")
    RESTART_SEC=$(prompt_input "RestartSec (seconds)" "5")
    WANTS_AFTER=$(prompt_input "After= (e.g. network.target)" "network.target")
    WANTS_BY=$(prompt_input "WantedBy= target" "multi-user.target")
    WORKING_DIR=$(prompt_input "WorkingDirectory (leave blank to skip)" "")
    ENV_FILE=$(prompt_input "EnvironmentFile path (leave blank to skip)" "")

    UNIT_FILE="/etc/systemd/system/${UNIT_NAME}.service"

    cat > "$UNIT_FILE" <<EOF
[Unit]
Description=${DESCRIPTION}
After=${WANTS_AFTER}
Wants=${WANTS_AFTER}

[Service]
Type=simple
User=${USER_RUN}
ExecStart=${EXEC_START}
Restart=${RESTART_POLICY}
RestartSec=${RESTART_SEC}
${WORKING_DIR:+WorkingDirectory=${WORKING_DIR}}
${ENV_FILE:+EnvironmentFile=${ENV_FILE}}
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=${WANTS_BY}
EOF
    ;;

  "Timer")
    UNIT_NAME=$(prompt_input "Timer name (no .timer extension)")
    DESCRIPTION=$(prompt_input "Description")
    SCHEDULE=$(prompt_input "OnCalendar schedule (e.g. daily, *-*-* 02:00:00)" "daily")
    SERVICE_UNIT=$(prompt_input "Service to activate (e.g. myapp.service)")

    UNIT_FILE="/etc/systemd/system/${UNIT_NAME}.timer"
    cat > "$UNIT_FILE" <<EOF
[Unit]
Description=${DESCRIPTION} Timer

[Timer]
OnCalendar=${SCHEDULE}
Persistent=true
Unit=${SERVICE_UNIT}

[Install]
WantedBy=timers.target
EOF
    ;;

  "Path")
    UNIT_NAME=$(prompt_input "Path unit name (no .path extension)")
    WATCH_PATH=$(prompt_input "Path to watch")
    SERVICE_UNIT=$(prompt_input "Service to activate")
    PATH_TYPE=$(menu "Watch type" "PathExists" "PathChanged" "PathModified" "DirectoryNotEmpty")
    UNIT_FILE="/etc/systemd/system/${UNIT_NAME}.path"
    cat > "$UNIT_FILE" <<EOF
[Unit]
Description=Watch ${WATCH_PATH}

[Path]
${PATH_TYPE}=${WATCH_PATH}
Unit=${SERVICE_UNIT}

[Install]
WantedBy=multi-user.target
EOF
    ;;

  exit) log_info "Aborted."; exit 0 ;;
esac

log_success "Unit file created: $UNIT_FILE"
echo ""
cat "$UNIT_FILE"
separator

systemctl daemon-reload
log_success "systemd daemon reloaded."

if confirm "Enable and start this unit now?"; then
  systemctl enable --now "${UNIT_NAME}.${UNIT_TYPE,,}"
  sleep 2
  systemctl status "${UNIT_NAME}.${UNIT_TYPE,,}" --no-pager || true
fi
