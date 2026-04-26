#!/usr/bin/env bash
# =============================================================================
# db_connection_tester.sh — Test database connectivity and credentials
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Database Connection Tester"

DB_TYPE=$(menu "Database type" "MySQL / MariaDB" "PostgreSQL" "MongoDB" "Redis" "SQLite")

test_result() {
  local db="$1" result="$2"
  if [[ "$result" == "ok" ]]; then
    log_success "Connection to $db: OK"
  else
    log_error "Connection to $db FAILED: $result"
  fi
}

case "$DB_TYPE" in
  "MySQL / MariaDB")
    HOST=$(prompt_input "Host" "localhost")
    PORT=$(prompt_input "Port" "3306")
    USER=$(prompt_input "User" "root")
    PASS=$(prompt_secret "Password")
    DB=$(prompt_input "Database (leave blank for any)" "")

    if mysql -h "$HOST" -P "$PORT" -u "$USER" -p"${PASS}" ${DB:+-D "$DB"} \
      -e "SELECT 1 AS ping;" 2>/dev/null | grep -q 1; then
      log_success "MySQL connection OK"
      mysql -h "$HOST" -P "$PORT" -u "$USER" -p"${PASS}" \
        -e "SELECT @@hostname, @@version, @@version_comment;" 2>/dev/null
    else
      log_error "MySQL connection FAILED"
    fi ;;

  "PostgreSQL")
    HOST=$(prompt_input "Host" "localhost")
    PORT=$(prompt_input "Port" "5432")
    USER=$(prompt_input "User" "postgres")
    PASS=$(prompt_secret "Password")
    DB=$(prompt_input "Database" "postgres")

    PGPASSWORD="$PASS" psql -h "$HOST" -p "$PORT" -U "$USER" -d "$DB" \
      -c "SELECT current_database(), current_user, version();" 2>/dev/null && \
      log_success "PostgreSQL connection OK" || log_error "PostgreSQL connection FAILED" ;;

  "MongoDB")
    URI=$(prompt_input "MongoDB URI" "mongodb://localhost:27017")
    if command -v mongosh &>/dev/null; then
      mongosh "$URI" --eval "db.adminCommand({ ping: 1 })" --quiet 2>/dev/null && \
        log_success "MongoDB connection OK" || log_error "MongoDB connection FAILED"
    elif command -v mongo &>/dev/null; then
      mongo "$URI" --eval "db.adminCommand({ ping: 1 })" --quiet 2>/dev/null && \
        log_success "MongoDB connection OK" || log_error "MongoDB connection FAILED"
    else
      log_error "mongosh / mongo not found."
    fi ;;

  "Redis")
    HOST=$(prompt_input "Host" "127.0.0.1")
    PORT=$(prompt_input "Port" "6379")
    PASS=$(prompt_secret "Password (blank if none)")
    ARGS=(-h "$HOST" -p "$PORT")
    [[ -n "$PASS" ]] && ARGS+=(-a "$PASS")
    RESULT=$(redis-cli "${ARGS[@]}" PING 2>/dev/null)
    [[ "$RESULT" == "PONG" ]] && log_success "Redis connection OK" || log_error "Redis connection FAILED (got: $RESULT)"
    redis-cli "${ARGS[@]}" INFO server 2>/dev/null | grep "redis_version" | sed 's/^/  /' ;;

  "SQLite")
    DB_FILE=$(prompt_input "Path to SQLite database file")
    [[ ! -f "$DB_FILE" ]] && { log_error "File not found: $DB_FILE"; exit 1; }
    sqlite3 "$DB_FILE" "SELECT sqlite_version();" 2>/dev/null && \
      log_success "SQLite connection OK to $DB_FILE" || log_error "SQLite connection FAILED" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
