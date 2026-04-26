#!/usr/bin/env bash
# =============================================================================
# permissions_audit.sh — Find world-writable, SUID/SGID, and unowned files
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Permissions Audit"

SEARCH_PATH=$(prompt_input "Search path" "/")
REPORT="/tmp/permissions_audit_$(date +%Y%m%d_%H%M%S).txt"

{
echo "Permissions Audit — $(date)"
echo "Host: $(hostname)"
echo "Search path: $SEARCH_PATH"
echo ""

log_step "World-writable files (excluding /proc, /sys, /dev)"
echo "=== WORLD-WRITABLE FILES ==="
find "$SEARCH_PATH" -xdev \( -path /proc -o -path /sys -o -path /dev \) -prune -o \
  -type f -perm -0002 -print 2>/dev/null | tee /dev/stderr | head -100
echo ""

log_step "World-writable directories"
echo "=== WORLD-WRITABLE DIRECTORIES ==="
find "$SEARCH_PATH" -xdev \( -path /proc -o -path /sys \) -prune -o \
  -type d -perm -0002 -print 2>/dev/null | grep -v '^\.$' | head -50
echo ""

log_step "SUID executables"
echo "=== SUID FILES ==="
find "$SEARCH_PATH" -xdev -type f -perm -4000 -print 2>/dev/null | \
  xargs ls -l 2>/dev/null | head -50
echo ""

log_step "SGID executables"
echo "=== SGID FILES ==="
find "$SEARCH_PATH" -xdev -type f -perm -2000 -print 2>/dev/null | \
  xargs ls -l 2>/dev/null | head -50
echo ""

log_step "Unowned files (no valid user)"
echo "=== UNOWNED FILES ==="
find "$SEARCH_PATH" -xdev -nouser -print 2>/dev/null | head -50
echo ""

log_step "Files with no group"
echo "=== NO-GROUP FILES ==="
find "$SEARCH_PATH" -xdev -nogroup -print 2>/dev/null | head -50

} 2>/dev/null | tee "$REPORT"

separator
log_success "Audit complete. Report saved: $REPORT"

if confirm "Fix world-writable files (remove others write bit)?"; then
  find "$SEARCH_PATH" -xdev \( -path /proc -o -path /sys \) -prune -o \
    -type f -perm -0002 -exec chmod o-w {} + 2>/dev/null
  log_success "Write bit removed from world-writable files."
fi
