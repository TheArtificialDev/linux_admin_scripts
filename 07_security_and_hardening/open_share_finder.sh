#!/usr/bin/env bash
# =============================================================================
# open_share_finder.sh — Scan for unprotected NFS/Samba shares on network
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Open Share Finder"

SUBNET=$(prompt_input "Network to scan (e.g. 192.168.1.0/24)")
REPORT="/tmp/open_shares_$(date +%Y%m%d_%H%M%S).txt"

{
echo "Open Share Scan — $(date)"
echo "Network: $SUBNET"
echo ""

log_step "Scanning for NFS shares (port 2049)..."
echo "=== NFS SHARES ==="
if command -v nmap &>/dev/null; then
  nmap -p 2049 --open --script nfs-ls,nfs-showmount "$SUBNET" 2>/dev/null | \
    grep -E "Nmap scan|open|Exports|PATH" | sed 's/^/  /'
elif command -v showmount &>/dev/null; then
  # Sweep with ping first
  IFS='/' read -r BASE PREFIX <<< "$SUBNET"
  IFS='.' read -r O1 O2 O3 _ <<< "$BASE"
  for i in $(seq 1 254); do
    IP="${O1}.${O2}.${O3}.${i}"
    if ping -c1 -W1 "$IP" &>/dev/null; then
      EXPORTS=$(showmount -e "$IP" 2>/dev/null)
      if [[ -n "$EXPORTS" ]]; then
        echo -e "  ${RED}EXPOSED${RESET} NFS: $IP"
        echo "$EXPORTS" | sed 's/^/    /'
      fi
    fi
  done
fi

separator

log_step "Scanning for Samba/SMB shares (port 445)..."
echo "=== SMB/SAMBA SHARES ==="
if command -v nmap &>/dev/null; then
  nmap -p 445 --open --script smb-enum-shares "$SUBNET" 2>/dev/null | \
    grep -E "Nmap scan|open|Share|ERROR" | sed 's/^/  /'
elif command -v smbclient &>/dev/null; then
  IFS='/' read -r BASE PREFIX <<< "$SUBNET"
  IFS='.' read -r O1 O2 O3 _ <<< "$BASE"
  for i in $(seq 1 254); do
    IP="${O1}.${O2}.${O3}.${i}"
    if ping -c1 -W1 "$IP" &>/dev/null; then
      SHARES=$(smbclient -L "$IP" -N 2>/dev/null)
      if [[ -n "$SHARES" ]]; then
        echo -e "  ${YELLOW}FOUND${RESET} SMB: $IP"
        echo "$SHARES" | grep -E "Disk|IPC" | sed 's/^/    /'
      fi
    fi
  done
fi

separator
echo "Scan complete: $(date)"
} | tee "$REPORT"

log_success "Report saved: $REPORT"
