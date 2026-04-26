#!/usr/bin/env bash
# =============================================================================
# repo_manager.sh — Add, remove, enable, disable package repositories
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

require_root
detect_distro

log_header "Repository Manager"

ACTION=$(menu "Repository Manager" \
  "List repositories" \
  "Add repository" \
  "Enable repository" \
  "Disable repository" \
  "Remove repository" \
  "Import GPG key" \
  "Add popular repo (Docker, EPEL, etc.)")

case "$ACTION" in
  "List repositories")
    case "$PKG_MGR" in
      apt)    ls /etc/apt/sources.list.d/ && cat /etc/apt/sources.list ;;
      dnf|yum) dnf repolist all 2>/dev/null || yum repolist all ;;
      pacman) cat /etc/pacman.conf | grep -A2 '\[' ;;
    esac ;;

  "Add repository")
    case "$PKG_MGR" in
      apt)
        REPO=$(prompt_input "Repository line (e.g. deb http://example.com/apt stable main)")
        FILE=$(prompt_input "Source file name" "custom")
        echo "$REPO" > "/etc/apt/sources.list.d/${FILE}.list"
        apt-get update && log_success "Repository added." ;;
      dnf|yum)
        REPO_URL=$(prompt_input "Repo URL (.repo file URL)")
        NAME=$(prompt_input "Repo name")
        curl -fsSL "$REPO_URL" -o "/etc/yum.repos.d/${NAME}.repo"
        dnf repolist 2>/dev/null || yum repolist && log_success "Repository added." ;;
    esac ;;

  "Enable repository")
    case "$PKG_MGR" in
      dnf|yum)
        dnf repolist disabled 2>/dev/null || yum repolist disabled
        REPO_ID=$(prompt_input "Repository ID to enable")
        dnf config-manager --set-enabled "$REPO_ID" 2>/dev/null || \
          yum-config-manager --enable "$REPO_ID"
        log_success "Repository $REPO_ID enabled." ;;
      apt)
        log_info "To enable a commented-out repo, edit the file in /etc/apt/sources.list.d/"
        ls /etc/apt/sources.list.d/ ;;
    esac ;;

  "Disable repository")
    case "$PKG_MGR" in
      dnf|yum)
        dnf repolist 2>/dev/null || yum repolist
        REPO_ID=$(prompt_input "Repository ID to disable")
        dnf config-manager --set-disabled "$REPO_ID" 2>/dev/null || \
          yum-config-manager --disable "$REPO_ID"
        log_success "Repository $REPO_ID disabled." ;;
    esac ;;

  "Remove repository")
    case "$PKG_MGR" in
      apt)
        ls /etc/apt/sources.list.d/
        FILE=$(prompt_input "File to remove (from /etc/apt/sources.list.d/)")
        rm -f "/etc/apt/sources.list.d/$FILE"
        apt-get update && log_success "Repository removed." ;;
      dnf|yum)
        ls /etc/yum.repos.d/
        FILE=$(prompt_input "File to remove (from /etc/yum.repos.d/)")
        rm -f "/etc/yum.repos.d/$FILE"
        log_success "Repository file removed." ;;
    esac ;;

  "Import GPG key")
    KEY_URL=$(prompt_input "GPG key URL")
    case "$PKG_MGR" in
      apt)    curl -fsSL "$KEY_URL" | gpg --dearmor > /tmp/repo.gpg
               install -m 644 /tmp/repo.gpg /usr/share/keyrings/
               log_success "GPG key imported." ;;
      dnf|yum) rpm --import "$KEY_URL" && log_success "GPG key imported." ;;
    esac ;;

  "Add popular repo (Docker, EPEL, etc.)")
    POPULAR=$(menu "Popular repositories" "Docker CE" "EPEL (RHEL/CentOS)" "NodeJS LTS" "PostgreSQL" "Nginx")
    case "$POPULAR" in
      "Docker CE")
        if [[ "$PKG_MGR" == "apt" ]]; then
          curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
          echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" > /etc/apt/sources.list.d/docker.list
          apt-get update
        else
          dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo 2>/dev/null || true
        fi
        log_success "Docker CE repository added." ;;
      "EPEL (RHEL/CentOS)")
        dnf install -y epel-release 2>/dev/null || yum install -y epel-release
        log_success "EPEL repository added." ;;
      *)
        log_warn "Auto-setup not implemented for $POPULAR. Add manually." ;;
    esac ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
