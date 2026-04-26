#!/usr/bin/env bash
# =============================================================================
# socket_activation_setup.sh — Create systemd socket-activated services
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Socket Activation Setup"

log_info "Socket activation starts services on-demand when a connection arrives."
log_info "This saves resources — the service only runs when needed."

UNIT_NAME=$(prompt_input "Unit name (e.g. myapp)")
DESCRIPTION=$(prompt_input "Description" "Socket-activated service")
LISTEN_PORT=$(prompt_input "TCP port to listen on (or path for Unix socket)")
EXEC_START=$(prompt_input "ExecStart command (will receive the socket via fd 0)")
RUN_USER=$(prompt_input "Run as user" "root")

# Determine socket type
if is_port "$LISTEN_PORT"; then
  SOCKET_TYPE="ListenStream=${LISTEN_PORT}"
  log_info "Creating TCP socket on port $LISTEN_PORT"
else
  SOCKET_TYPE="ListenStream=${LISTEN_PORT}"
  log_info "Creating Unix socket at $LISTEN_PORT"
fi

SOCKET_FILE="/etc/systemd/system/${UNIT_NAME}.socket"
SERVICE_FILE="/etc/systemd/system/${UNIT_NAME}.service"

cat > "$SOCKET_FILE" <<EOF
[Unit]
Description=${DESCRIPTION} Socket

[Socket]
${SOCKET_TYPE}
Accept=yes

[Install]
WantedBy=sockets.target
EOF

cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=${DESCRIPTION}
Requires=${UNIT_NAME}.socket

[Service]
Type=simple
User=${RUN_USER}
ExecStart=${EXEC_START}
StandardInput=socket
StandardOutput=socket
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

log_success "Socket unit created: $SOCKET_FILE"
log_success "Service unit created: $SERVICE_FILE"

systemctl daemon-reload

cat "$SOCKET_FILE"
separator
cat "$SERVICE_FILE"
separator

if confirm "Enable and start socket now?"; then
  systemctl enable --now "${UNIT_NAME}.socket"
  sleep 2
  systemctl status "${UNIT_NAME}.socket" --no-pager
  log_success "Socket activation configured."
  log_info "Test with: telnet localhost $LISTEN_PORT  or  ss -tlnp | grep $LISTEN_PORT"
fi
