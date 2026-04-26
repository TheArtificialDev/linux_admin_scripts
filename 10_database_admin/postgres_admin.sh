#!/usr/bin/env bash
# =============================================================================
# postgres_admin.sh — PostgreSQL DBA tasks: roles, schemas, vacuum, backup
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

check_deps psql

log_header "PostgreSQL Admin"

PG_USER=$(prompt_input "PostgreSQL superuser" "postgres")
PG_HOST=$(prompt_input "Host" "localhost")
PG_PORT=$(prompt_input "Port" "5432")

psql_exec() { sudo -u "$PG_USER" psql -h "$PG_HOST" -p "$PG_PORT" -c "$1" 2>/dev/null; }
psql_db() { sudo -u "$PG_USER" psql -h "$PG_HOST" -p "$PG_PORT" -d "$2" -c "$1" 2>/dev/null; }

ACTION=$(menu "PostgreSQL Admin" \
  "Show version and status" \
  "List databases" \
  "Create database" \
  "Drop database" \
  "List roles/users" \
  "Create role" \
  "Alter role password" \
  "Drop role" \
  "List schemas and tables" \
  "Show running queries" \
  "Kill a query" \
  "VACUUM database" \
  "ANALYZE database" \
  "Show table sizes" \
  "Show database sizes" \
  "Enable pg_stat_statements" \
  "Show slow queries")

case "$ACTION" in
  "Show version and status")
    psql_exec "SELECT version();"
    psql_exec "SELECT pg_postmaster_start_time() AS started;"
    psql_exec "SELECT count(*) AS active_connections FROM pg_stat_activity WHERE state='active';" ;;

  "List databases")
    psql_exec "\l+" ;;

  "Create database")
    DB=$(prompt_input "Database name")
    OWNER=$(prompt_input "Owner role" "$PG_USER")
    TEMPLATE=$(prompt_input "Template" "template0")
    ENCODING=$(prompt_input "Encoding" "UTF8")
    psql_exec "CREATE DATABASE \"${DB}\" WITH OWNER \"${OWNER}\" TEMPLATE ${TEMPLATE} ENCODING '${ENCODING}';"
    log_success "Database '$DB' created." ;;

  "Drop database")
    psql_exec "\l"
    DB=$(prompt_input "Database to drop")
    log_warn "This permanently removes '$DB' and all its data!"
    confirm "Drop '$DB'?" "n" || exit 0
    psql_exec "DROP DATABASE IF EXISTS \"${DB}\";"
    log_success "Database '$DB' dropped." ;;

  "List roles/users")
    psql_exec "\du+" ;;

  "Create role")
    ROLE=$(prompt_input "Role name")
    PASS=$(prompt_secret "Password (leave blank for no-login role)")
    LOGIN=$(prompt_input "Can login? [y/n]" "y")
    SUPERUSER=$(prompt_input "Superuser? [y/n]" "n")
    CREATEDB=$(prompt_input "Can create DBs? [y/n]" "n")
    OPTS="ROLE \"${ROLE}\""
    [[ "$LOGIN" =~ ^[Yy]$ ]] && OPTS="$OPTS LOGIN PASSWORD '${PASS}'"
    [[ "$SUPERUSER" =~ ^[Yy]$ ]] && OPTS="$OPTS SUPERUSER"
    [[ "$CREATEDB" =~ ^[Yy]$ ]] && OPTS="$OPTS CREATEDB"
    psql_exec "CREATE $OPTS;"
    log_success "Role '$ROLE' created." ;;

  "Alter role password")
    ROLE=$(prompt_input "Role name")
    PASS=$(prompt_secret "New password")
    psql_exec "ALTER ROLE \"${ROLE}\" PASSWORD '${PASS}';"
    log_success "Password changed for '$ROLE'." ;;

  "Drop role")
    ROLE=$(prompt_input "Role to drop")
    psql_exec "DROP ROLE IF EXISTS \"${ROLE}\";"
    log_success "Role '$ROLE' dropped." ;;

  "List schemas and tables")
    DB=$(prompt_input "Database to inspect")
    psql_db "\dt+" "$DB" ;;

  "Show running queries")
    psql_exec "SELECT pid, now() - pg_stat_activity.query_start AS duration, query, state
               FROM pg_stat_activity WHERE state != 'idle' ORDER BY duration DESC;" ;;

  "Kill a query")
    psql_exec "SELECT pid, query FROM pg_stat_activity WHERE state='active';"
    PID=$(prompt_input "PID to terminate")
    psql_exec "SELECT pg_terminate_backend($PID);" && log_success "Query $PID terminated." ;;

  "VACUUM database")
    DB=$(prompt_input "Database to vacuum")
    FULL=$(prompt_input "Full VACUUM? [y/n]" "n")
    ANALYZE=$(prompt_input "Also ANALYZE? [y/n]" "y")
    CMD="VACUUM"
    [[ "$FULL" =~ ^[Yy]$ ]] && CMD="$CMD FULL"
    [[ "$ANALYZE" =~ ^[Yy]$ ]] && CMD="$CMD ANALYZE"
    log_step "Running $CMD on $DB..."
    psql_db "$CMD;" "$DB"
    log_success "VACUUM complete." ;;

  "ANALYZE database")
    DB=$(prompt_input "Database")
    psql_db "ANALYZE VERBOSE;" "$DB"
    log_success "ANALYZE complete." ;;

  "Show table sizes")
    DB=$(prompt_input "Database")
    psql_db "SELECT relname AS table, pg_size_pretty(pg_total_relation_size(relid)) AS total_size
             FROM pg_catalog.pg_statio_user_tables ORDER BY pg_total_relation_size(relid) DESC LIMIT 20;" "$DB" ;;

  "Show database sizes")
    psql_exec "SELECT datname, pg_size_pretty(pg_database_size(datname)) AS size FROM pg_database ORDER BY pg_database_size(datname) DESC;" ;;

  "Enable pg_stat_statements")
    psql_exec "CREATE EXTENSION IF NOT EXISTS pg_stat_statements;"
    log_success "pg_stat_statements enabled. Add 'shared_preload_libraries = pg_stat_statements' to postgresql.conf for full tracking." ;;

  "Show slow queries")
    DB=$(prompt_input "Database (must have pg_stat_statements)" "postgres")
    MIN_MS=$(prompt_input "Minimum average time (ms)" "100")
    psql_db "SELECT query, calls, round(mean_exec_time::numeric,2) AS avg_ms, round(total_exec_time::numeric,2) AS total_ms
             FROM pg_stat_statements WHERE mean_exec_time > ${MIN_MS}
             ORDER BY mean_exec_time DESC LIMIT 15;" "$DB" ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
