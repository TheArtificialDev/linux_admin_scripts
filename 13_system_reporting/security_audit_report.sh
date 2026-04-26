#!/usr/bin/env bash
# =============================================================================
# security_audit_report.sh — Summarize all security posture items
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Security Audit Report"

REPORT="/tmp/security_audit_$(hostname)_$(date +%Y%m%d_%H%M%S).txt"
PASS=0; WARN=0; FAIL=0

check() {
  local status="$1" msg="$2"
  case "$status" in
    pass) echo -e "  ${GREEN}[PASS]${RESET} $msg"; echo "[PASS] $msg" >> "$REPORT"; (( PASS++ )) ;;
    warn) echo -e "  ${YELLOW}[WARN]${RESET} $msg"; echo "[WARN] $msg" >> "$REPORT"; (( WARN++ )) ;;
    fail) echo -e "  ${RED}[FAIL]${RESET} $msg"; echo "[FAIL] $msg" >> "$REPORT"; (( FAIL++ )) ;;
  esac
}

{
echo "Security Audit Report — $(date)"
echo "Host: $(hostname)"
echo ""
} > "$REPORT"

log_step "User Account Security"
ROOT_SHELLS=$(awk -F: '($3==0 && $1!="root") {print $1}' /etc/passwd)
[[ -z "$ROOT_SHELLS" ]] && check pass "No unexpected UID 0 accounts" || check fail "Extra UID 0 accounts: $ROOT_SHELLS"

EMPTY_PASS=$(awk -F: '($2=="" || $2=="!") && $3>=1000 {print $1}' /etc/shadow 2>/dev/null)
[[ -z "$EMPTY_PASS" ]] && check pass "No accounts with empty passwords" || check fail "Empty password accounts: $EMPTY_PASS"

check $(grep -qE "^PASS_MAX_DAYS\s+([1-9][0-9])" /etc/login.defs && echo pass || echo warn) "Password max age configured"

log_step "SSH Security"
[[ -f /etc/ssh/sshd_config ]] || { check fail "sshd_config not found"; }
PROOT=$(grep -i "^PermitRootLogin" /etc/ssh/sshd_config 2>/dev/null | awk '{print $2}')
[[ "$PROOT" == "no" ]] && check pass "PermitRootLogin = no" || check fail "PermitRootLogin = $PROOT"

PPASS=$(grep -i "^PasswordAuthentication" /etc/ssh/sshd_config 2>/dev/null | awk '{print $2}')
[[ "$PPASS" == "no" ]] && check pass "PasswordAuthentication = no" || check warn "PasswordAuthentication = $PPASS"

log_step "Firewall"
if systemctl is-active firewalld &>/dev/null || ufw status 2>/dev/null | grep -q "active"; then
  check pass "Firewall is active"
elif iptables -L 2>/dev/null | grep -q "Chain"; then
  check warn "Using iptables (no ufw/firewalld)"
else
  check fail "No active firewall detected"
fi

log_step "Security Tools"
command -v fail2ban-client &>/dev/null && systemctl is-active fail2ban &>/dev/null && \
  check pass "fail2ban is installed and active" || check warn "fail2ban not active"
command -v rkhunter &>/dev/null && check pass "rkhunter installed" || check warn "rkhunter not installed"
[[ -f /var/lib/aide/aide.db ]] && check pass "AIDE database initialized" || check warn "AIDE not configured"

log_step "Kernel Security"
ASLR=$(cat /proc/sys/kernel/randomize_va_space)
[[ "$ASLR" == "2" ]] && check pass "ASLR enabled (=2)" || check fail "ASLR = $ASLR (should be 2)"
DMESG=$(cat /proc/sys/kernel/dmesg_restrict)
[[ "$DMESG" == "1" ]] && check pass "dmesg restricted to root" || check warn "dmesg_restrict = $DMESG"
SYN=$(cat /proc/sys/net/ipv4/tcp_syncookies)
[[ "$SYN" == "1" ]] && check pass "TCP SYN cookies enabled" || check fail "SYN cookies disabled"

log_step "SUID/SGID Files"
SUID_COUNT=$(find / -perm /6000 -type f 2>/dev/null | wc -l)
(( SUID_COUNT < 30 )) && check pass "SUID/SGID count OK ($SUID_COUNT)" || \
  check warn "High SUID/SGID count: $SUID_COUNT (review with permissions_audit.sh)"

log_step "Unpatched Packages"
detect_distro
case "$PKG_MGR" in
  apt)
    UPGRADABLE=$(apt list --upgradable 2>/dev/null | grep -c "upgradable" || echo 0)
    (( UPGRADABLE == 0 )) && check pass "No pending updates" || check warn "$UPGRADABLE package(s) pending update"
    SECURITY=$(apt list --upgradable 2>/dev/null | grep -ic "security" || echo 0)
    (( SECURITY == 0 )) && check pass "No security updates pending" || check fail "$SECURITY security update(s) pending" ;;
  dnf|yum)
    SEC_COUNT=$(dnf check-update --security 2>/dev/null | grep -c "." || echo 0)
    (( SEC_COUNT == 0 )) && check pass "No security updates pending" || check fail "$SEC_COUNT security updates pending" ;;
esac

separator
echo ""
echo -e "  ${BOLD}Summary:${RESET}"
echo -e "  ${GREEN}PASS${RESET}: $PASS"
echo -e "  ${YELLOW}WARN${RESET}: $WARN"
echo -e "  ${RED}FAIL${RESET}: $FAIL"
echo -e "  Report: $REPORT"

[[ "$FAIL" -gt 0 ]] && echo -e "\n  ${RED}⚠ Security issues found — review FAIL items above.${RESET}"
[[ "$FAIL" -eq 0 && "$WARN" -gt 0 ]] && echo -e "\n  ${YELLOW}Review WARN items to improve security posture.${RESET}"
[[ "$FAIL" -eq 0 && "$WARN" -eq 0 ]] && log_success "All security checks passed!"
