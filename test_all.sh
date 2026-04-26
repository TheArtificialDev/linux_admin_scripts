#!/usr/bin/env bash
# =============================================================================
# test_all.sh — Syntax-check and validate all 134 scripts
# =============================================================================
set -euo pipefail

REPO_ROOT="$(dirname "$0")"
PASS=0; FAIL=0; SKIP=0
LOG="/tmp/test_all_$(date +%Y%m%d_%H%M%S).log"

# Colors
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BOLD='\033[1m'; RESET='\033[0m'

echo -e "\n${BOLD}╔══════════════════════════════════════╗${RESET}"
echo -e "${BOLD}║   Linux Admin Script Suite — Tests   ║${RESET}"
echo -e "${BOLD}╚══════════════════════════════════════╝${RESET}\n"
echo "Log: $LOG"
echo ""

{
echo "Test run — $(date)"
echo ""
} > "$LOG"

test_script() {
  local script="$1"
  local rel="${script#$REPO_ROOT/}"

  # Syntax check
  if bash -n "$script" 2>/tmp/bash_err_$$; then
    echo -e "  ${GREEN}[PASS]${RESET} $rel"
    echo "[PASS] $rel" >> "$LOG"
    (( PASS++ ))
  else
    echo -e "  ${RED}[FAIL]${RESET} $rel"
    cat /tmp/bash_err_$$ | sed 's/^/         /' | tee -a "$LOG"
    (( FAIL++ ))
  fi
  rm -f /tmp/bash_err_$$
}

check_executable() {
  local script="$1"
  [[ -x "$script" ]] || {
    echo -e "  ${YELLOW}[WARN]${RESET} Not executable: ${script#$REPO_ROOT/}"
    (( SKIP++ ))
  }
}

echo -e "${BOLD}── Checking shared library ──${RESET}"
test_script "$REPO_ROOT/lib/common.sh"

echo ""
echo -e "${BOLD}── Syntax checking all scripts ──${RESET}"

while IFS= read -r script; do
  [[ "$script" == "$REPO_ROOT/test_all.sh" ]] && continue
  [[ "$script" == *.sh ]] || continue
  test_script "$script"
  check_executable "$script"
done < <(find "$REPO_ROOT" -name "*.sh" | sort)

echo ""
echo -e "${BOLD}── Results ──${RESET}"
echo -e "  ${GREEN}PASSED${RESET} : $PASS"
echo -e "  ${RED}FAILED${RESET} : $FAIL"
echo -e "  ${YELLOW}WARNINGS${RESET}: $SKIP (not executable)"
echo ""

if [[ "$FAIL" -gt 0 ]]; then
  echo -e "  ${RED}✗ $FAIL script(s) failed syntax check. Review $LOG${RESET}"
  exit 1
else
  echo -e "  ${GREEN}✔ All $PASS scripts passed syntax validation.${RESET}"
fi
