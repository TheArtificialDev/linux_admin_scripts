#!/usr/bin/env bash
# =============================================================================
# ssh_tunnel_manager.sh — Create/manage local, remote, and dynamic SSH tunnels
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

TUNNEL_DIR="/var/lib/ssh_tunnels"
mkdir -p "$TUNNEL_DIR"

log_header "SSH Tunnel Manager"

ACTION=$(menu "SSH Tunnel Manager" \
  "Create local port forward" \
  "Create remote port forward" \
  "Create dynamic SOCKS proxy" \
  "List active tunnels" \
  "Kill a tunnel" \
  "Kill all tunnels")

case "$ACTION" in
  "Create local port forward")
    log_info "Local forward: local-port → remote-host:remote-port via SSH jump host"
    SSH_HOST=$(prompt_input "SSH server (jump host)")
    SSH_USER=$(prompt_input "SSH user" "$(whoami)")
    SSH_PORT=$(prompt_input "SSH port" "22")
    LOCAL_PORT=$(prompt_input "Local port to listen on")
    REMOTE_HOST=$(prompt_input "Remote destination host" "localhost")
    REMOTE_PORT=$(prompt_input "Remote destination port")
    TUNNEL_NAME="local_${LOCAL_PORT}_to_${REMOTE_PORT}"

    ssh -f -N -L "${LOCAL_PORT}:${REMOTE_HOST}:${REMOTE_PORT}" \
        -p "$SSH_PORT" "${SSH_USER}@${SSH_HOST}" \
        -o StrictHostKeyChecking=accept-new \
        -o ServerAliveInterval=30

    PID=$(pgrep -f "ssh.*-L.*${LOCAL_PORT}:${REMOTE_HOST}:${REMOTE_PORT}" | head -1)
    echo "$PID $TUNNEL_NAME" >> "$TUNNEL_DIR/active.list"
    log_success "Local forward active: localhost:$LOCAL_PORT → $REMOTE_HOST:$REMOTE_PORT (PID $PID)" ;;

  "Create remote port forward")
    log_info "Remote forward: remote-port on SSH server → local-host:local-port"
    SSH_HOST=$(prompt_input "SSH server")
    SSH_USER=$(prompt_input "SSH user" "$(whoami)")
    REMOTE_PORT=$(prompt_input "Remote port on SSH server")
    LOCAL_HOST=$(prompt_input "Local host to expose" "localhost")
    LOCAL_PORT=$(prompt_input "Local port to expose")
    TUNNEL_NAME="remote_${REMOTE_PORT}_to_${LOCAL_PORT}"

    ssh -f -N -R "${REMOTE_PORT}:${LOCAL_HOST}:${LOCAL_PORT}" \
        "${SSH_USER}@${SSH_HOST}" \
        -o ServerAliveInterval=30

    PID=$(pgrep -f "ssh.*-R.*${REMOTE_PORT}:${LOCAL_HOST}:${LOCAL_PORT}" | head -1)
    echo "$PID $TUNNEL_NAME" >> "$TUNNEL_DIR/active.list"
    log_success "Remote forward active: ${SSH_HOST}:$REMOTE_PORT → $LOCAL_HOST:$LOCAL_PORT (PID $PID)" ;;

  "Create dynamic SOCKS proxy")
    SSH_HOST=$(prompt_input "SSH server")
    SSH_USER=$(prompt_input "SSH user" "$(whoami)")
    SOCKS_PORT=$(prompt_input "Local SOCKS port" "1080")

    ssh -f -N -D "${SOCKS_PORT}" "${SSH_USER}@${SSH_HOST}" \
        -o ServerAliveInterval=30

    PID=$(pgrep -f "ssh.*-D.*${SOCKS_PORT}" | head -1)
    echo "$PID socks_${SOCKS_PORT}" >> "$TUNNEL_DIR/active.list"
    log_success "SOCKS5 proxy listening on localhost:$SOCKS_PORT (PID $PID)"
    log_info "Configure your browser to use SOCKS5 proxy: 127.0.0.1:$SOCKS_PORT" ;;

  "List active tunnels")
    log_step "Active SSH tunnels"
    pgrep -a ssh 2>/dev/null | grep -E '\-(L|R|D)' | while read -r pid cmd; do
      echo -e "  ${GREEN}●${RESET} PID ${BOLD}$pid${RESET}: $cmd"
    done || log_info "No active SSH tunnels found." ;;

  "Kill a tunnel")
    pgrep -a ssh 2>/dev/null | grep -E '\-(L|R|D)'
    PID=$(prompt_input "PID to kill")
    kill "$PID" && log_success "Tunnel PID $PID killed." ;;

  "Kill all tunnels")
    confirm "Kill all SSH tunnels?" "n" || exit 0
    pkill -f "ssh.*-[LRD]" 2>/dev/null && log_success "All SSH tunnels killed." || log_warn "No tunnels found." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
