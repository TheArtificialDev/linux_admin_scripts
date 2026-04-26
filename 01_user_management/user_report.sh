#!/usr/bin/env bash
# =============================================================================
# user_report.sh — Generate a full report of users, groups, and sudo rights
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "User & Group Report"

REPORT_FILE="/tmp/user_report_$(date +%Y%m%d_%H%M%S).txt"

{
echo "=============================="
echo " Linux User Report — $(date)"
echo " Host: $(hostname)"
echo "=============================="

echo -e "\n--- ALL USERS ---"
awk -F: '$3 >= 1000 && $1 != "nobody" {
  printf "%-15s UID:%-6s GID:%-6s Home:%-20s Shell:%s\n", $1, $3, $4, $6, $7
}' /etc/passwd

echo -e "\n--- ALL GROUPS ---"
awk -F: '{printf "%-20s GID:%-6s Members:%s\n", $1, $3, $4}' /etc/group

echo -e "\n--- SUDO USERS ---"
echo "[sudo/wheel group members]"
getent group sudo 2>/dev/null | cut -d: -f4 | tr ',' '\n' | sed 's/^/  sudo: /'
getent group wheel 2>/dev/null | cut -d: -f4 | tr ',' '\n' | sed 's/^/  wheel: /'
echo "[/etc/sudoers.d entries]"
for f in /etc/sudoers.d/*; do
  [[ -f "$f" ]] && echo "  $f:" && grep -v '^#' "$f" | grep -v '^$' | sed 's/^/    /'
done

echo -e "\n--- LOCKED ACCOUNTS ---"
awk -F: '$2 ~ /^!/ || $2 ~ /^\*/ {print $1}' /etc/shadow

echo -e "\n--- PASSWORD EXPIRY SUMMARY ---"
while IFS=: read -r user _; do
  [[ "$user" =~ ^# ]] && continue
  uid=$(id -u "$user" 2>/dev/null || true)
  [[ -z "$uid" ]] || (( uid < 1000 )) && continue
  info=$(chage -l "$user" 2>/dev/null | grep "Password expires" | cut -d: -f2 | tr -d ' ')
  printf "  %-15s expires: %s\n" "$user" "${info:-unknown}"
done < /etc/passwd

echo -e "\n--- LAST LOGINS ---"
lastlog 2>/dev/null | tail -n +2 | grep -v 'Never logged in' | head -30

echo -e "\nReport generated: $(date)"
} | tee "$REPORT_FILE"

log_success "Report saved: $REPORT_FILE"
