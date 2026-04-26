#!/usr/bin/env bash
# =============================================================================
# kernel_hardening.sh — Apply sysctl security parameters
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
SYSCTL_FILE="/etc/sysctl.d/99-hardening.conf"

log_header "Kernel Security Hardening"

log_step "Current relevant sysctl values"
sysctl kernel.randomize_va_space kernel.dmesg_restrict net.ipv4.conf.all.rp_filter \
       net.ipv4.conf.all.log_martians net.ipv4.icmp_echo_ignore_broadcasts 2>/dev/null | \
       sed 's/^/  /'

if confirm "Apply CIS-aligned kernel hardening settings?" "y"; then
  backup_file /etc/sysctl.conf

  cat > "$SYSCTL_FILE" <<'EOF'
# =============================================
# Kernel Security Hardening — applied by kernel_hardening.sh
# =============================================

## ASLR — address space layout randomization
kernel.randomize_va_space = 2

## Restrict dmesg to root
kernel.dmesg_restrict = 1

## Hide kernel pointers in /proc
kernel.kptr_restrict = 2

## Disable SysRq
kernel.sysrq = 0

## Limit core dump info exposure
fs.suid_dumpable = 0

## Restrict ptrace scope
kernel.yama.ptrace_scope = 2

## Network — prevent IP spoofing
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1

## Network — ignore ICMP broadcast
net.ipv4.icmp_echo_ignore_broadcasts = 1

## Ignore ICMP errors from bogus responses
net.ipv4.icmp_ignore_bogus_error_responses = 1

## Log martian packets (suspicious source IPs)
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1

## Do not accept source routed packets
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0

## Do not accept redirects
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0

## Do not send redirects
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0

## Disable IPv6 if not needed
# net.ipv6.conf.all.disable_ipv6 = 1

## TCP SYN cookie protection
net.ipv4.tcp_syncookies = 1

## Protect against time-wait assassination
net.ipv4.tcp_rfc1337 = 1

## Increase ephemeral port range
net.ipv4.ip_local_port_range = 2048 65535

## Enable ExecShield (if supported)
# kernel.exec-shield = 1
EOF

  sysctl -p "$SYSCTL_FILE" 2>/dev/null
  log_success "Kernel hardening parameters applied: $SYSCTL_FILE"

  log_step "Applied values"
  sysctl -a 2>/dev/null | grep -E "randomize_va|dmesg_restrict|kptr_restrict|rp_filter|tcp_syncookies" | sed 's/^/  /'
fi

if confirm "Disable unused kernel modules (USB storage, DCCP, SCTP, TIPC)?"; then
  MODPROBE_FILE="/etc/modprobe.d/hardening.conf"
  cat > "$MODPROBE_FILE" <<'EOF'
install usb-storage /bin/true
install dccp /bin/true
install sctp /bin/true
install rds /bin/true
install tipc /bin/true
install n-hdlc /bin/true
install ax25 /bin/true
install netrom /bin/true
install x25 /bin/true
install rose /bin/true
install decnet /bin/true
EOF
  log_success "Unused kernel modules blacklisted: $MODPROBE_FILE"
  log_warn "Reboot required for module blacklist to take full effect."
fi
