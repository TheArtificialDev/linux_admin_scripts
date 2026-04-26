#!/usr/bin/env bash
# =============================================================================
# swap_manager.sh — Add, remove, or resize swap space (file or partition)
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root

log_header "Swap Manager"

show_swap() {
  log_step "Current swap status"
  swapon --show
  free -h
}

ACTION=$(menu "Swap Manager" \
  "Show swap status" \
  "Add swap file" \
  "Add swap partition" \
  "Remove swap file" \
  "Adjust swappiness" \
  "Disable all swap temporarily")

case "$ACTION" in
  "Show swap status") show_swap ;;

  "Add swap file")
    SWAP_FILE=$(prompt_input "Swap file path" "/swapfile")
    SIZE_GB=$(prompt_input "Size in GB" "2")
    if [[ -f "$SWAP_FILE" ]]; then
      log_warn "File already exists: $SWAP_FILE"
      confirm "Overwrite?" "n" || exit 0
      swapoff "$SWAP_FILE" 2>/dev/null || true
    fi
    log_info "Creating ${SIZE_GB}GB swap file at $SWAP_FILE..."
    spinner_start "Allocating..."
    fallocate -l "${SIZE_GB}G" "$SWAP_FILE" 2>/dev/null || dd if=/dev/zero of="$SWAP_FILE" bs=1M count=$(( SIZE_GB * 1024 ))
    spinner_stop
    chmod 600 "$SWAP_FILE"
    mkswap "$SWAP_FILE"
    swapon "$SWAP_FILE"
    log_success "Swap file active."

    if confirm "Make permanent (add to /etc/fstab)?"; then
      backup_file /etc/fstab
      grep -q "$SWAP_FILE" /etc/fstab || echo "$SWAP_FILE none swap sw 0 0" >> /etc/fstab
      log_success "Added to /etc/fstab."
    fi
    show_swap ;;

  "Add swap partition")
    lsblk
    PART=$(prompt_input "Partition to use as swap (e.g. /dev/sdb2)")
    [[ ! -b "$PART" ]] && { log_error "Block device not found."; exit 1; }
    log_warn "This will destroy data on $PART."
    confirm "Continue?" "n" || exit 0
    mkswap "$PART"
    swapon "$PART"
    log_success "Swap partition active."
    if confirm "Make permanent (/etc/fstab)?"; then
      backup_file /etc/fstab
      UUID=$(blkid -s UUID -o value "$PART")
      echo "UUID=$UUID none swap sw 0 0" >> /etc/fstab
      log_success "Added to /etc/fstab."
    fi
    show_swap ;;

  "Remove swap file")
    swapon --show
    SWAP_FILE=$(prompt_input "Swap file path to remove" "/swapfile")
    swapoff "$SWAP_FILE" && log_success "Swap disabled."
    if confirm "Delete the swap file?"; then rm -f "$SWAP_FILE"; log_success "Deleted."; fi
    if confirm "Remove from /etc/fstab?"; then
      backup_file /etc/fstab
      grep -v "$SWAP_FILE" /etc/fstab > /tmp/fstab_new && mv /tmp/fstab_new /etc/fstab
      log_success "Removed from /etc/fstab."
    fi ;;

  "Adjust swappiness")
    CURRENT=$(cat /proc/sys/vm/swappiness)
    log_info "Current swappiness: $CURRENT (0=avoid swap, 100=aggressively swap)"
    NEW_VAL=$(prompt_input "New swappiness value (0-100)" "10")
    sysctl vm.swappiness="$NEW_VAL"
    if confirm "Make persistent (/etc/sysctl.conf)?"; then
      sed -i '/vm.swappiness/d' /etc/sysctl.conf
      echo "vm.swappiness = $NEW_VAL" >> /etc/sysctl.conf
      log_success "Swappiness set to $NEW_VAL permanently."
    fi ;;

  "Disable all swap temporarily")
    confirm "Disable ALL swap? (not permanent)" "n" || exit 0
    swapoff -a
    log_warn "All swap disabled until next reboot or manual re-enable." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
