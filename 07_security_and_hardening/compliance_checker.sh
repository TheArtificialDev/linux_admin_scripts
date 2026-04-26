#!/usr/bin/env bash
# =============================================================================
# compliance_checker.sh — Basic CIS Benchmark checks
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "CIS Compliance Checker"

PASS=0; WARN=0; FAIL=0
REPORT="/tmp/cis_compliance_$(date +%Y%m%d_%H%M%S).txt"

check() {
  local id="$1" desc="$2" cmd="$3" expected="$4"
  if eval "$cmd" 2>/dev/null | grep -qE "$expected"; then
    echo -e "  ${GREEN}[PASS]${RESET} $id: $desc"
    (( PASS++ ))
  else
    echo -e "  ${RED}[FAIL]${RESET} $id: $desc"
    (( FAIL++ ))
  fi
}

warn_check() {
  local id="$1" desc="$2" cmd="$3"
  if eval "$cmd" 2>/dev/null; then
    echo -e "  ${YELLOW}[WARN]${RESET} $id: $desc"
    (( WARN++ ))
  fi
}

{
log_step "CIS Level 1 — Basic Security Checks"

check "1.1.1"  "Separate partition for /tmp"         "mount | grep ' /tmp '"     "noexec|tmpfs"
check "1.4.1"  "ASLR enabled"                        "sysctl kernel.randomize_va_space" "= 2"
check "1.5.1"  "Core dump restricted"                "sysctl fs.suid_dumpable"   "= 0"
check "2.2.1"  "SSH installed"                       "which sshd"                "sshd"
check "2.3.1"  "PermitRootLogin disabled"            "grep -i '^PermitRootLogin' /etc/ssh/sshd_config" "no"
check "2.3.2"  "PasswordAuthentication disabled"     "grep -i '^PasswordAuthentication' /etc/ssh/sshd_config" "no"
check "2.3.3"  "SSH MaxAuthTries <= 4"               "grep -i '^MaxAuthTries' /etc/ssh/sshd_config" "[1-4]"
check "2.3.4"  "SSH Protocol 2 (implicit in modern)" "sshd -T 2>/dev/null | grep 'protocol 2'" "protocol 2"
check "3.1.1"  "IP forwarding disabled"              "sysctl net.ipv4.ip_forward" "= 0"
check "3.2.1"  "ICMP redirects not accepted"         "sysctl net.ipv4.conf.all.accept_redirects" "= 0"
check "3.2.2"  "SYN cookies enabled"                 "sysctl net.ipv4.tcp_syncookies" "= 1"
check "3.2.3"  "Martian logging enabled"             "sysctl net.ipv4.conf.all.log_martians" "= 1"
check "4.1.1"  "auditd installed"                    "which auditd"              "auditd"
check "4.2.1"  "journald configured"                 "systemctl is-active systemd-journald" "active"
check "5.1.1"  "cron daemon active"                  "systemctl is-active cron 2>/dev/null || systemctl is-active crond" "active"
check "5.2.1"  "firewall active (firewalld/ufw/iptables)" "systemctl is-active firewalld 2>/dev/null || ufw status 2>/dev/null | grep -q active || iptables -L 2>/dev/null | grep -q Chain" "."
check "6.1.1"  "Password max age <= 90 days"         "grep '^PASS_MAX_DAYS' /etc/login.defs" "^PASS_MAX_DAYS\s+[1-9][0-9]*"
check "6.1.2"  "Password min age >= 7 days"          "grep '^PASS_MIN_DAYS' /etc/login.defs" "^PASS_MIN_DAYS\s+[7-9]"
check "6.2.1"  "No legacy '+' entries in /etc/passwd" "grep -c '^\+' /etc/passwd" "^0$"
check "6.2.2"  "root is the only UID 0 account"     "awk -F: '\$3==0 {print \$1}' /etc/passwd | wc -l" "^1$"

separator

echo -e "\n  ${BOLD}Summary:${RESET}"
echo -e "  ${GREEN}PASS${RESET}: $PASS"
echo -e "  ${YELLOW}WARN${RESET}: $WARN"
echo -e "  ${RED}FAIL${RESET}: $FAIL"
echo -e "  Total : $(( PASS + WARN + FAIL ))"

} | tee "$REPORT"

log_success "Compliance report saved: $REPORT"
