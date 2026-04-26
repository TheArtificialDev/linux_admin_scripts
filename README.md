# Linux Admin Scripts

A comprehensive library of **134 interactive, production-grade Bash scripts** for the most common and time-consuming Linux administration workflows.

---

## Features

- ✅ **Interactive** — prompts with sensible defaults
- ✅ **Error handling** — `set -euo pipefail` + EXIT traps in every script
- ✅ **Distro-agnostic** — auto-detects apt / dnf / yum / pacman
- ✅ **Dry-run mode** — `--dry-run` flag for safe testing
- ✅ **File logging** — `--log <file>` to capture all output
- ✅ **Colored output** — clear ✔ success / ✘ error indicators
- ✅ **Backup-before-change** — destructive scripts create timestamped backups

---

## Quick Start

```bash
git clone <repo>
cd linux_admin_scripts
chmod +x lib/common.sh
# Make all scripts executable:
find . -name "*.sh" -exec chmod +x {} \;

# Run any script:
sudo ./01_user_management/create_user.sh
sudo ./07_security_and_hardening/ssh_hardening.sh --dry-run
```

---

## Directory Layout

```
linux_admin_scripts/
├── README.md
├── lib/
│   └── common.sh                   # Shared: colors, logging, prompts, traps
├── 01_user_management/             # 12 scripts
├── 02_file_and_disk/               # 14 scripts
├── 03_process_management/          # 8 scripts
├── 04_networking/                  # 14 scripts
├── 05_package_management/          # 8 scripts
├── 06_service_management/          # 10 scripts
├── 07_security_and_hardening/      # 14 scripts
├── 08_backup_and_restore/          # 10 scripts
├── 09_monitoring_and_logging/      # 12 scripts
├── 10_database_admin/              # 10 scripts
├── 11_web_server_admin/            # 10 scripts
├── 12_cron_and_scheduling/         # 4 scripts
├── 13_system_info_and_reporting/   # 8 scripts
└── test_all.sh                     # Syntax-check all scripts
```

---

## Script Index

### 01 — User Management

| Script | Description |
|--------|-------------|
| `create_user.sh` | Interactive user creation: username, home, shell, groups, password |
| `bulk_create_users.sh` | Create multiple users from a CSV file |
| `delete_user.sh` | Remove user with optional home/mail spool cleanup |
| `lock_unlock_user.sh` | Toggle account lock status with audit log |
| `password_policy.sh` | Set password aging, complexity, and expiry per user |
| `sudo_manager.sh` | Add/remove sudo privileges; show current sudo users |
| `user_session_audit.sh` | Show all active sessions, last logins, failed attempts |
| `group_manager.sh` | Create/delete groups, add/remove members |
| `ssh_key_deploy.sh` | Generate or deploy SSH keys to authorized_keys |
| `user_quota_manager.sh` | Set disk quotas per user or group |
| `user_report.sh` | Generate full report of all users, groups, sudo rights |
| `expire_inactive_accounts.sh` | Find and lock accounts inactive for N days |

### 02 — File and Disk Management

| Script | Description |
|--------|-------------|
| `disk_usage_report.sh` | Colorized disk usage by mount point and top consumers |
| `find_large_files.sh` | Find files over N MB with interactive delete option |
| `find_old_files.sh` | Locate files older than N days; archive or delete |
| `directory_cleanup.sh` | Clean temp dirs, old logs, cache with confirmation |
| `partition_manager.sh` | View, create, format partitions (interactive wrapper) |
| `lvm_manager.sh` | Create/extend/remove LVM volumes interactively |
| `mount_manager.sh` | Mount/unmount filesystems; add persistent fstab entries |
| `nfs_setup.sh` | Configure NFS server exports or mount remote NFS shares |
| `samba_setup.sh` | Set up Samba shares with user authentication |
| `permissions_audit.sh` | Find world-writable, SUID/SGID, and unowned files |
| `bulk_rename.sh` | Rename files by pattern with preview before applying |
| `symlink_manager.sh` | Create, list, verify, and repair broken symlinks |
| `filesystem_check.sh` | Run fsck on unmounted partitions with results summary |
| `swap_manager.sh` | Add/remove/resize swap space (file or partition) |

### 03 — Process Management

| Script | Description |
|--------|-------------|
| `top_processes.sh` | Show top N processes by CPU/memory with kill option |
| `process_monitor.sh` | Watch a specific process; alert and restart if it dies |
| `zombie_cleaner.sh` | Detect zombie processes and reap their parents |
| `kill_by_name.sh` | Find and kill processes by name with confirmation |
| `resource_limiter.sh` | Set cgroup CPU/memory limits for a process |
| `background_job_manager.sh` | Launch, list, and manage background jobs with nohup |
| `oom_analyzer.sh` | Parse dmesg/OOM logs and show what was killed and why |
| `core_dump_manager.sh` | Configure core dump paths, analyze existing dumps |

### 04 — Networking

| Script | Description |
|--------|-------------|
| `ip_config.sh` | View/set static IP, gateway, DNS |
| `firewall_manager.sh` | Interactive iptables/nftables/firewalld rule management |
| `open_ports_audit.sh` | List all listening ports with process owners |
| `bandwidth_monitor.sh` | Real-time interface bandwidth usage with history |
| `dns_diagnostics.sh` | Comprehensive DNS lookup, trace, and reverse lookup |
| `ssh_tunnel_manager.sh` | Create/manage local, remote, and dynamic SSH tunnels |
| `vpn_manager.sh` | Connect/disconnect OpenVPN or WireGuard tunnels |
| `network_scan.sh` | Ping sweep + port scan on a subnet |
| `hosts_manager.sh` | Add, remove, list /etc/hosts entries safely |
| `ssl_certificate_checker.sh` | Check cert expiry for domains; alert if under N days |
| `network_bonding_setup.sh` | Configure NIC bonding/teaming for redundancy |
| `vlan_manager.sh` | Create and manage VLAN interfaces |
| `traffic_shaper.sh` | Apply tc qdisc rules for bandwidth limiting |
| `connectivity_tester.sh` | Test connectivity to a list of hosts/ports with report |

### 05 — Package Management

| Script | Description |
|--------|-------------|
| `system_update.sh` | Full system update with pre/post snapshot option |
| `package_audit.sh` | List installed packages, versions, and pending updates |
| `bulk_install.sh` | Install packages from a manifest file |
| `remove_unused_packages.sh` | Find and remove orphaned/unused packages |
| `repo_manager.sh` | Add, remove, enable, or disable repositories |
| `package_pin.sh` | Hold/pin packages at specific versions |
| `rpm_deb_inspector.sh` | Inspect package contents, dependencies, changelogs |
| `software_inventory.sh` | Generate full installed software inventory to CSV |

### 06 — Service Management

| Script | Description |
|--------|-------------|
| `service_manager.sh` | Start/stop/restart/reload services with status check |
| `service_watchdog.sh` | Monitor a service and auto-restart on failure |
| `systemd_unit_creator.sh` | Interactively create a new systemd unit file |
| `failed_services_report.sh` | Show all failed units with journal excerpts |
| `boot_time_analyzer.sh` | Boot time analysis with top slow units highlighted |
| `cron_to_systemd_migrator.sh` | Convert cron jobs to systemd timers |
| `service_dependency_map.sh` | Show requires/wants dependency tree for a unit |
| `journald_manager.sh` | Configure journald retention, vacuum old logs |
| `init_system_info.sh` | Detect init system and show runlevel/target info |
| `socket_activation_setup.sh` | Create systemd socket-activated services |

### 07 — Security and Hardening

| Script | Description |
|--------|-------------|
| `ssh_hardening.sh` | Apply CIS-aligned sshd_config hardening with backup |
| `fail2ban_manager.sh` | Install, configure, and manage fail2ban jails |
| `auditd_setup.sh` | Configure auditd rules for login, file, command auditing |
| `selinux_manager.sh` | Get/set SELinux mode, troubleshoot AVC denials |
| `apparmor_manager.sh` | Load/unload AppArmor profiles, check violations |
| `rootkit_scanner.sh` | Run rkhunter/chkrootkit, show summary report |
| `cve_vulnerability_checker.sh` | Check installed packages against known CVEs |
| `file_integrity_monitor.sh` | Setup AIDE/Tripwire and run integrity checks |
| `two_factor_ssh.sh` | Configure Google Authenticator TOTP for SSH |
| `password_strength_audit.sh` | Check passwords against pwquality/cracklib policy |
| `open_share_finder.sh` | Scan for unprotected NFS/Samba shares on network |
| `kernel_hardening.sh` | Apply sysctl security parameters |
| `certificate_manager.sh` | Generate, sign, and renew TLS certificates |
| `compliance_checker.sh` | Run basic CIS Benchmark checks and produce a report |

### 08 — Backup and Restore

| Script | Description |
|--------|-------------|
| `full_backup.sh` | Full system backup using tar with compression and checksum |
| `incremental_backup.sh` | rsync-based incremental backup with rotation |
| `database_backup.sh` | Backup MySQL/PostgreSQL/MongoDB with compression |
| `restore_from_backup.sh` | Interactive restore with backup selection and integrity check |
| `backup_rotation.sh` | Rotate backups keeping daily/weekly/monthly copies |
| `remote_sync.sh` | Sync directories to remote host over SSH/rsync |
| `snapshot_manager.sh` | Create/list/restore LVM or Btrfs snapshots |
| `backup_health_checker.sh` | Verify backup integrity, age, and size expectations |
| `cloud_backup.sh` | Push backups to S3/GCS/Azure Blob with rclone |
| `disaster_recovery_test.sh` | Simulate restore from backup; verify data integrity |

### 09 — Monitoring and Logging

| Script | Description |
|--------|-------------|
| `system_health_check.sh` | Quick dashboard: CPU, memory, disk, load average |
| `resource_usage_tracker.sh` | Log CPU/RAM/disk over time to CSV for trending |
| `log_analyzer.sh` | Parse syslog/auth.log for errors, warnings, and anomalies |
| `alert_setup.sh` | Configure email/Slack webhook alerts for thresholds |
| `uptime_reporter.sh` | Generate uptime/SLA report from system logs |
| `dmesg_analyzer.sh` | Categorize and highlight dmesg errors/warnings |
| `disk_io_monitor.sh` | Real-time disk I/O stats with process identification |
| `memory_pressure_analyzer.sh` | Detect swapping, OOM risk, and memory leaks |
| `network_log_analyzer.sh` | Parse firewall/auth logs for suspicious network activity |
| `log_rotation_setup.sh` | Configure logrotate rules for custom log files |
| `prometheus_node_setup.sh` | Install and configure prometheus node_exporter |
| `custom_metric_pusher.sh` | Push custom metrics to Prometheus Pushgateway |

### 10 — Database Administration

| Script | Description |
|--------|-------------|
| `mysql_user_manager.sh` | Create/drop MySQL users; grant/revoke privileges |
| `mysql_performance_check.sh` | Slow query log analysis and top queries |
| `postgres_user_manager.sh` | Manage PostgreSQL roles and permissions |
| `postgres_vacuum_analyze.sh` | Run VACUUM/ANALYZE on tables; show bloat report |
| `database_size_report.sh` | Show database/table sizes across MySQL/PostgreSQL |
| `replication_status_checker.sh` | Check MySQL/PostgreSQL replication lag and errors |
| `mongo_admin.sh` | MongoDB user management, stats, and index analysis |
| `redis_manager.sh` | Redis flush, key analysis, memory report, config check |
| `db_connection_monitor.sh` | Show connections, idle connections, lock waits |
| `database_restore.sh` | Interactive restore from SQL dump or binary backup |

### 11 — Web Server Administration

| Script | Description |
|--------|-------------|
| `nginx_vhost_manager.sh` | Create/delete/toggle Nginx virtual hosts |
| `apache_vhost_manager.sh` | Create/delete/toggle Apache virtual hosts |
| `ssl_deploy.sh` | Deploy Let's Encrypt or custom SSL cert to vhost |
| `web_server_status.sh` | Show Nginx/Apache status, active connections, error rate |
| `access_log_analyzer.sh` | Parse access logs: top IPs, URLs, status codes, bots |
| `web_performance_test.sh` | Run ab/wrk benchmark against an endpoint |
| `rate_limit_setup.sh` | Configure Nginx/Apache rate limiting and IP blocking |
| `reverse_proxy_setup.sh` | Configure Nginx reverse proxy with health checks |
| `web_cache_manager.sh` | Manage Nginx/Varnish cache, purge by URL pattern |
| `web_server_hardening.sh` | Apply OWASP-aligned web server security headers |

### 12 — Cron and Scheduling

| Script | Description |
|--------|-------------|
| `cron_manager.sh` | List, add, edit, remove cron jobs interactively |
| `cron_audit.sh` | Show all system and user crontabs with last-run info |
| `at_job_manager.sh` | Schedule one-off jobs with `at`, list and cancel |
| `job_failure_alerter.sh` | Wrap any cron job and send alert on failure |

### 13 — System Info and Reporting

| Script | Description |
|--------|-------------|
| `system_inventory.sh` | Full hardware/software inventory report (JSON + text) |
| `kernel_info.sh` | Kernel version, modules, parameters, and update check |
| `hardware_diagnostics.sh` | CPU, RAM, disk SMART, temperature, and PCI device report |
| `environment_diff.sh` | Compare two systems: packages, config, services |
| `change_log_generator.sh` | Auto-generate a changelog from script run history |
| `pre_upgrade_checklist.sh` | Run pre-flight checks before major OS upgrade |
| `post_install_setup.sh` | Post-install hardening and configuration wizard |
| `system_clone_prep.sh` | Prepare a system for cloning |

---

## Common Flags (all scripts)

| Flag | Description |
|------|-------------|
| `--dry-run` | Preview all actions without making changes |
| `--log <file>` | Write output to a log file in addition to stdout |

---

## Error Handling

Every script uses:
```bash
set -euo pipefail   # abort on error, unset vars, pipe failures
trap '_on_exit' EXIT # print success/failure on exit
```

Scripts that modify files **back up** before changing.  
Scripts that need root check with a clear message before doing anything.

---

## Running Tests

```bash
./test_all.sh        # Syntax check every script
```
