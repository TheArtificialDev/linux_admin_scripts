#!/usr/bin/env bash
# =============================================================================
# user_session_audit.sh — Show active sessions, login history, failed attempts
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "User Session Audit"

log_step "Currently logged-in users"
who -a 2>/dev/null || w

separator

log_step "Last 20 logins"
last -n 20 -F 2>/dev/null || last -n 20

separator

log_step "Failed SSH login attempts (last 50)"
AUTHLOG=""
for f in /var/log/auth.log /var/log/secure /var/log/audit/audit.log; do
  [[ -f "$f" ]] && AUTHLOG="$f" && break
done

if [[ -n "$AUTHLOG" ]]; then
  grep -i "failed\|invalid\|authentication failure" "$AUTHLOG" 2>/dev/null | tail -50 | \
    awk '{print $1,$2,$3,$9,$11}' | \
    sort | uniq -c | sort -rn | head -20 || true
else
  log_warn "No auth log found."
fi

separator

log_step "Top offending IPs (brute force candidates)"
if [[ -n "$AUTHLOG" ]]; then
  grep -i "invalid user\|failed password" "$AUTHLOG" 2>/dev/null | \
    grep -oP '(\d{1,3}\.){3}\d{1,3}' | sort | uniq -c | sort -rn | head -15 | \
    awk '{printf "  %5d attempts from %s\n", $1, $2}' || true
fi

separator

log_step "Active SSH sessions"
ss -tnp 2>/dev/null | grep ':22' | awk '{print $5, $6}' || netstat -tnp 2>/dev/null | grep ':22' || true

separator

log_step "Users who have never logged in"
while IFS=: read -r user _ uid _; do
  (( uid >= 1000 )) || continue
  last_login=$(lastlog -u "$user" 2>/dev/null | tail -1 | grep -i "never" || true)
  [[ -n "$last_login" ]] && echo "  $user — Never logged in"
done < /etc/passwd

log_success "Audit complete."
