#!/usr/bin/env bash
# =============================================================================
# lib/common.sh — Shared functions for all Linux Admin Scripts
# Source this file at the top of every script:
#   source "$(dirname "$0")/../lib/common.sh"
# =============================================================================

# ---------------------------------------------------------------------------
# Colors & formatting
# ---------------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

# ---------------------------------------------------------------------------
# Logging helpers
# ---------------------------------------------------------------------------
LOG_FILE=""          # Set to a path to enable file logging
SCRIPT_NAME="${BASH_SOURCE[1]:-script}"

log_info()    { echo -e "${CYAN}[INFO]${RESET}  $*"; _log_to_file "INFO"  "$*"; }
log_success() { echo -e "${GREEN}[OK]${RESET}    $*"; _log_to_file "OK"    "$*"; }
log_warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*" >&2; _log_to_file "WARN"  "$*"; }
log_error()   { echo -e "${RED}[ERROR]${RESET} $*" >&2; _log_to_file "ERROR" "$*"; }
log_step()    { echo -e "\n${BOLD}${BLUE}==> $*${RESET}"; _log_to_file "STEP"  "$*"; }
log_header()  {
  local title="$*"
  local line
  line=$(printf '%*s' "${#title}" '' | tr ' ' '─')
  echo -e "\n${BOLD}${MAGENTA}┌─${line}─┐${RESET}"
  echo -e "${BOLD}${MAGENTA}│ ${title} │${RESET}"
  echo -e "${BOLD}${MAGENTA}└─${line}─┘${RESET}\n"
}

_log_to_file() {
  [[ -z "$LOG_FILE" ]] && return 0
  local level="$1"; shift
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$level] $*" >> "$LOG_FILE"
}

# ---------------------------------------------------------------------------
# Privilege checking
# ---------------------------------------------------------------------------
require_root() {
  if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    log_error "This script must be run as root."
    echo -e "  ${DIM}Try: sudo $0 $*${RESET}" >&2
    exit 1
  fi
}

is_root() { [[ "${EUID:-$(id -u)}" -eq 0 ]]; }

# ---------------------------------------------------------------------------
# Dependency checking
# ---------------------------------------------------------------------------
# Usage: check_deps cmd1 cmd2 cmd3 ...
check_deps() {
  local missing=()
  for cmd in "$@"; do
    if ! command -v "$cmd" &>/dev/null; then
      missing+=("$cmd")
    fi
  done

  if [[ ${#missing[@]} -gt 0 ]]; then
    log_warn "Missing required tools: ${missing[*]}"
    if confirm "Attempt to install missing packages?"; then
      _install_packages "${missing[@]}"
    else
      log_error "Cannot continue without: ${missing[*]}"
      exit 1
    fi
  fi
}

_install_packages() {
  local pkgs=("$@")
  if command -v apt-get &>/dev/null; then
    log_info "Installing via apt-get: ${pkgs[*]}"
    sudo apt-get install -y "${pkgs[@]}"
  elif command -v dnf &>/dev/null; then
    log_info "Installing via dnf: ${pkgs[*]}"
    sudo dnf install -y "${pkgs[@]}"
  elif command -v yum &>/dev/null; then
    log_info "Installing via yum: ${pkgs[*]}"
    sudo yum install -y "${pkgs[@]}"
  elif command -v pacman &>/dev/null; then
    log_info "Installing via pacman: ${pkgs[*]}"
    sudo pacman -S --noconfirm "${pkgs[@]}"
  else
    log_error "Cannot detect package manager. Install manually: ${pkgs[*]}"
    exit 1
  fi
}

# ---------------------------------------------------------------------------
# Distro detection
# ---------------------------------------------------------------------------
detect_distro() {
  if [[ -f /etc/os-release ]]; then
    # shellcheck source=/dev/null
    source /etc/os-release
    DISTRO_ID="${ID:-unknown}"
    DISTRO_NAME="${NAME:-unknown}"
    DISTRO_VERSION="${VERSION_ID:-unknown}"
  else
    DISTRO_ID="unknown"
    DISTRO_NAME="Unknown Linux"
    DISTRO_VERSION="unknown"
  fi

  # Package manager
  if command -v apt-get &>/dev/null; then
    PKG_MGR="apt"
    PKG_INSTALL="apt-get install -y"
    PKG_REMOVE="apt-get remove -y"
    PKG_UPDATE="apt-get update"
  elif command -v dnf &>/dev/null; then
    PKG_MGR="dnf"
    PKG_INSTALL="dnf install -y"
    PKG_REMOVE="dnf remove -y"
    PKG_UPDATE="dnf check-update || true"
  elif command -v yum &>/dev/null; then
    PKG_MGR="yum"
    PKG_INSTALL="yum install -y"
    PKG_REMOVE="yum remove -y"
    PKG_UPDATE="yum check-update || true"
  else
    PKG_MGR="unknown"
    PKG_INSTALL=""
    PKG_REMOVE=""
    PKG_UPDATE=""
  fi

  export DISTRO_ID DISTRO_NAME DISTRO_VERSION PKG_MGR PKG_INSTALL PKG_REMOVE PKG_UPDATE
}

# ---------------------------------------------------------------------------
# Interactive prompts
# ---------------------------------------------------------------------------

# confirm "Are you sure?" → returns 0 (yes) or 1 (no)
# confirm "Question?" "y"  → default yes
# confirm "Question?" "n"  → default no
confirm() {
  local prompt="${1:-Continue?}"
  local default="${2:-n}"
  local answer

  if [[ "$default" == "y" ]]; then
    read -rp "$(echo -e "${YELLOW}${prompt}${RESET} [Y/n] ")" answer
    answer="${answer:-y}"
  else
    read -rp "$(echo -e "${YELLOW}${prompt}${RESET} [y/N] ")" answer
    answer="${answer:-n}"
  fi

  [[ "$answer" =~ ^[Yy]$ ]]
}

# prompt_input "Label" "default_value" → echoes user input or default
prompt_input() {
  local label="${1:-Input}"
  local default="${2:-}"
  local value

  if [[ -n "$default" ]]; then
    read -rp "$(echo -e "${CYAN}${label}${RESET} [${DIM}${default}${RESET}]: ")" value
    echo "${value:-$default}"
  else
    read -rp "$(echo -e "${CYAN}${label}${RESET}: ")" value
    echo "$value"
  fi
}

# prompt_secret "Password" → reads without echo
prompt_secret() {
  local label="${1:-Password}"
  local value
  read -rsp "$(echo -e "${CYAN}${label}${RESET}: ")" value
  echo ""  # newline after hidden input
  echo "$value"
}

# menu "Title" opt1 opt2 opt3 → prints menu, reads choice, echoes selected option
menu() {
  local title="$1"; shift
  local options=("$@")
  local choice

  echo -e "\n${BOLD}${title}${RESET}"
  for i in "${!options[@]}"; do
    printf "  ${CYAN}%2d)${RESET} %s\n" "$((i+1))" "${options[$i]}"
  done
  echo -e "   ${DIM}0) Exit${RESET}"

  while true; do
    read -rp $'\n'"Select [0-${#options[@]}]: " choice
    if [[ "$choice" == "0" ]]; then
      echo "exit"
      return 0
    elif [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#options[@]} )); then
      echo "${options[$((choice-1))]}"
      return 0
    else
      echo -e "${RED}Invalid selection. Try again.${RESET}" >&2
    fi
  done
}

# ---------------------------------------------------------------------------
# Spinner for long operations
# ---------------------------------------------------------------------------
_SPINNER_PID=""

spinner_start() {
  local msg="${1:-Working...}"
  local frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
  (
    i=0
    while true; do
      printf "\r${CYAN}${frames[$i]}${RESET} %s" "$msg"
      i=$(( (i+1) % ${#frames[@]} ))
      sleep 0.1
    done
  ) &
  _SPINNER_PID=$!
  disown "$_SPINNER_PID" 2>/dev/null || true
}

spinner_stop() {
  if [[ -n "$_SPINNER_PID" ]]; then
    kill "$_SPINNER_PID" 2>/dev/null || true
    _SPINNER_PID=""
    printf "\r\033[K"  # clear spinner line
  fi
}

# ---------------------------------------------------------------------------
# EXIT trap helpers
# ---------------------------------------------------------------------------
_CLEANUP_FUNCS=()
_SCRIPT_START_TIME=$(date +%s)

register_cleanup() {
  _CLEANUP_FUNCS+=("$1")
}

_on_exit() {
  local exit_code=$?
  spinner_stop
  for fn in "${_CLEANUP_FUNCS[@]}"; do
    "$fn" 2>/dev/null || true
  done
  local elapsed=$(( $(date +%s) - _SCRIPT_START_TIME ))
  if [[ $exit_code -eq 0 ]]; then
    echo -e "\n${GREEN}✔ Script completed successfully${RESET} ${DIM}(${elapsed}s)${RESET}"
  else
    echo -e "\n${RED}✘ Script exited with error code ${exit_code}${RESET} ${DIM}(${elapsed}s)${RESET}"
  fi
}

trap '_on_exit' EXIT
trap 'log_error "Interrupted."; exit 130' INT TERM

# ---------------------------------------------------------------------------
# Backup helper
# ---------------------------------------------------------------------------
# backup_file /etc/ssh/sshd_config → copies to /etc/ssh/sshd_config.bak.YYYYMMDD_HHMMSS
backup_file() {
  local file="$1"
  if [[ ! -f "$file" ]]; then
    log_warn "Cannot backup — file not found: $file"
    return 1
  fi
  local backup="${file}.bak.$(date '+%Y%m%d_%H%M%S')"
  cp -p "$file" "$backup"
  log_info "Backed up: ${DIM}$backup${RESET}"
  echo "$backup"
}

# ---------------------------------------------------------------------------
# Version comparison
# ---------------------------------------------------------------------------
version_gte() { [[ "$(printf '%s\n' "$1" "$2" | sort -V | head -1)" == "$2" ]]; }

# ---------------------------------------------------------------------------
# Dry-run wrapper
# ---------------------------------------------------------------------------
DRY_RUN=false

dry_run_cmd() {
  if [[ "$DRY_RUN" == true ]]; then
    echo -e "${YELLOW}[DRY-RUN]${RESET} Would run: $*"
  else
    "$@"
  fi
}

# Parse --dry-run and --log flags from script arguments
parse_common_flags() {
  local args=()
  for arg in "$@"; do
    case "$arg" in
      --dry-run) DRY_RUN=true; log_warn "Dry-run mode enabled — no changes will be made." ;;
      --log=*)   LOG_FILE="${arg#--log=}"; log_info "Logging to: $LOG_FILE" ;;
      --log)     shift; LOG_FILE="$1"; log_info "Logging to: $LOG_FILE" ;;
      *)         args+=("$arg") ;;
    esac
  done
  # Return remaining args
  printf '%s\n' "${args[@]}"
}

# ---------------------------------------------------------------------------
# Misc utilities
# ---------------------------------------------------------------------------
human_bytes() {
  local bytes=$1
  if   (( bytes >= 1073741824 )); then printf "%.2f GiB" "$(echo "scale=2; $bytes/1073741824" | bc)"
  elif (( bytes >= 1048576    )); then printf "%.2f MiB" "$(echo "scale=2; $bytes/1048576" | bc)"
  elif (( bytes >= 1024       )); then printf "%.2f KiB" "$(echo "scale=2; $bytes/1024" | bc)"
  else printf "%d B" "$bytes"; fi
}

is_ip() { [[ "$1" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; }
is_port() { [[ "$1" =~ ^[0-9]+$ ]] && (( $1 >= 1 && $1 <= 65535 )); }

# Print a separator line
separator() { echo -e "${DIM}$(printf '─%.0s' $(seq 1 60))${RESET}"; }

# Require a non-empty variable
require_var() {
  local name="$1" value="${2:-}"
  if [[ -z "$value" ]]; then
    log_error "Required value missing: $name"
    exit 1
  fi
}
