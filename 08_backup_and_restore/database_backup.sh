#!/usr/bin/env bash
# =============================================================================
# database_backup.sh — Backup MySQL/PostgreSQL/MongoDB with compression
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Database Backup"

DB_TYPE=$(menu "Database type" "MySQL / MariaDB" "PostgreSQL" "MongoDB" "All detected")
BACKUP_DIR=$(prompt_input "Backup directory" "/backup/databases")
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
mkdir -p "$BACKUP_DIR"

backup_mysql() {
  local host="${1:-localhost}" user="${2:-root}" pass="${3:-}"
  local pass_arg=""
  [[ -n "$pass" ]] && pass_arg="-p${pass}"
  log_step "Backing up all MySQL databases..."
  DATABASES=$(mysql -h "$host" -u "$user" ${pass_arg} -e "SHOW DATABASES;" 2>/dev/null | \
    grep -Ev "^(Database|information_schema|performance_schema|mysql|sys)$")
  for db in $DATABASES; do
    OUT="${BACKUP_DIR}/${db}_${TIMESTAMP}.sql.gz"
    spinner_start "Backing up $db..."
    mysqldump -h "$host" -u "$user" ${pass_arg} \
      --single-transaction --routines --triggers "$db" 2>/dev/null | gzip > "$OUT"
    spinner_stop
    log_success "MySQL: $db → $OUT ($(du -sh "$OUT" | cut -f1))"
  done
}

backup_postgres() {
  local user="${1:-postgres}"
  log_step "Backing up all PostgreSQL databases..."
  DBS=$(sudo -u "$user" psql -t -c "SELECT datname FROM pg_database WHERE datistemplate = false;" 2>/dev/null)
  for db in $DBS; do
    db=$(echo "$db" | tr -d ' ')
    [[ -z "$db" ]] && continue
    OUT="${BACKUP_DIR}/${db}_${TIMESTAMP}.pgdump"
    spinner_start "Backing up $db..."
    sudo -u "$user" pg_dump -Fc "$db" > "$OUT" 2>/dev/null
    spinner_stop
    log_success "PostgreSQL: $db → $OUT ($(du -sh "$OUT" | cut -f1))"
  done
}

backup_mongo() {
  local uri="${1:-mongodb://localhost:27017}"
  log_step "Backing up MongoDB..."
  OUT="${BACKUP_DIR}/mongo_${TIMESTAMP}"
  spinner_start "Dumping MongoDB..."
  mongodump --uri="$uri" --out="$OUT" 2>/dev/null
  spinner_stop
  tar -czf "${OUT}.tar.gz" -C "$BACKUP_DIR" "$(basename "$OUT")"
  rm -rf "$OUT"
  log_success "MongoDB → ${OUT}.tar.gz ($(du -sh "${OUT}.tar.gz" | cut -f1))"
}

case "$DB_TYPE" in
  "MySQL / MariaDB")
    check_deps mysqldump
    HOST=$(prompt_input "Host" "localhost")
    USER=$(prompt_input "MySQL user" "root")
    PASS=$(prompt_secret "MySQL password")
    backup_mysql "$HOST" "$USER" "$PASS" ;;

  "PostgreSQL")
    check_deps pg_dump
    PG_USER=$(prompt_input "PostgreSQL superuser" "postgres")
    backup_postgres "$PG_USER" ;;

  "MongoDB")
    check_deps mongodump
    URI=$(prompt_input "MongoDB URI" "mongodb://localhost:27017")
    backup_mongo "$URI" ;;

  "All detected")
    command -v mysqldump &>/dev/null && {
      USER=$(prompt_input "MySQL user" "root")
      PASS=$(prompt_secret "MySQL password")
      backup_mysql "localhost" "$USER" "$PASS"
    }
    command -v pg_dump &>/dev/null && backup_postgres "postgres"
    command -v mongodump &>/dev/null && backup_mongo ;;

  exit) log_info "Aborted."; exit 0 ;;
esac

separator
log_step "Backup summary"
ls -lh "$BACKUP_DIR" | grep "$TIMESTAMP" | awk '{printf "  %s  %s\n", $5, $9}'
log_success "All database backups complete."
