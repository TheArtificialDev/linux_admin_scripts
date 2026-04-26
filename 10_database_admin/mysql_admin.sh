#!/usr/bin/env bash
# =============================================================================
# mysql_admin.sh — MySQL/MariaDB DBA tasks: users, backups, query analysis
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

check_deps mysql mysqladmin

log_header "MySQL / MariaDB Admin"

# Get credentials
MYSQL_HOST=$(prompt_input "MySQL host" "localhost")
MYSQL_USER=$(prompt_input "MySQL user" "root")
MYSQL_PASS=$(prompt_secret "MySQL password")
MYSQL_PASS_ARG="-p${MYSQL_PASS}"

mysql_exec() { mysql -h "$MYSQL_HOST" -u "$MYSQL_USER" "${MYSQL_PASS_ARG}" -e "$1" 2>/dev/null; }
mysql_exec_db() { mysql -h "$MYSQL_HOST" -u "$MYSQL_USER" "${MYSQL_PASS_ARG}" "$1" -e "$2" 2>/dev/null; }

ACTION=$(menu "MySQL Admin" \
  "Server status" \
  "List databases" \
  "Create database" \
  "Drop database" \
  "List users" \
  "Create user and grant" \
  "Revoke user privileges" \
  "Drop user" \
  "Show running queries" \
  "Kill a query" \
  "Show slow query log status" \
  "Enable slow query log" \
  "Analyze table" \
  "Repair table" \
  "Show replication status" \
  "Flush privileges/logs")

case "$ACTION" in
  "Server status")
    mysqladmin -h "$MYSQL_HOST" -u "$MYSQL_USER" "${MYSQL_PASS_ARG}" status 2>/dev/null
    mysql_exec "SHOW GLOBAL STATUS LIKE 'Threads_connected';"
    mysql_exec "SHOW GLOBAL STATUS LIKE 'Questions';"
    mysql_exec "SHOW GLOBAL VARIABLES LIKE 'max_connections';" ;;

  "List databases")
    mysql_exec "SHOW DATABASES;" ;;

  "Create database")
    DB=$(prompt_input "Database name")
    CHARSET=$(prompt_input "Character set" "utf8mb4")
    COLLATION=$(prompt_input "Collation" "utf8mb4_unicode_ci")
    mysql_exec "CREATE DATABASE IF NOT EXISTS \`${DB}\` CHARACTER SET ${CHARSET} COLLATE ${COLLATION};"
    log_success "Database '$DB' created." ;;

  "Drop database")
    mysql_exec "SHOW DATABASES;" | tail -n +2
    DB=$(prompt_input "Database to DROP")
    log_warn "This will permanently delete '$DB' and ALL its data!"
    confirm "Drop database '$DB'?" "n" || exit 0
    mysql_exec "DROP DATABASE IF EXISTS \`${DB}\`;"
    log_success "Database '$DB' dropped." ;;

  "List users")
    mysql_exec "SELECT user, host, account_locked, password_expired FROM mysql.user ORDER BY user;" ;;

  "Create user and grant")
    USER=$(prompt_input "New username")
    UHOST=$(prompt_input "Allowed host (e.g. localhost, %)" "localhost")
    UPASS=$(prompt_secret "New user password")
    DB=$(prompt_input "Grant access to database (* for all)" "*")
    PRIVS=$(prompt_input "Privileges (e.g. ALL, SELECT,INSERT)" "ALL")
    mysql_exec "CREATE USER IF NOT EXISTS '${USER}'@'${UHOST}' IDENTIFIED BY '${UPASS}';"
    mysql_exec "GRANT ${PRIVS} ON \`${DB}\`.* TO '${USER}'@'${UHOST}';"
    mysql_exec "FLUSH PRIVILEGES;"
    log_success "User '$USER'@'$UHOST' created and granted $PRIVS on $DB." ;;

  "Revoke user privileges")
    USER=$(prompt_input "Username")
    UHOST=$(prompt_input "Host" "localhost")
    DB=$(prompt_input "Database to revoke from (* for all)" "*")
    PRIVS=$(prompt_input "Privileges to revoke" "ALL")
    mysql_exec "REVOKE ${PRIVS} ON \`${DB}\`.* FROM '${USER}'@'${UHOST}';"
    mysql_exec "FLUSH PRIVILEGES;"
    log_success "Revoked $PRIVS from '$USER'@'$UHOST' on $DB." ;;

  "Drop user")
    USER=$(prompt_input "Username")
    UHOST=$(prompt_input "Host" "localhost")
    mysql_exec "DROP USER IF EXISTS '${USER}'@'${UHOST}';"
    mysql_exec "FLUSH PRIVILEGES;"
    log_success "User '$USER'@'$UHOST' dropped." ;;

  "Show running queries")
    mysql_exec "SHOW FULL PROCESSLIST;" ;;

  "Kill a query")
    mysql_exec "SHOW PROCESSLIST;"
    QID=$(prompt_input "Process ID to kill")
    mysql_exec "KILL $QID;" && log_success "Process $QID killed." ;;

  "Show slow query log status")
    mysql_exec "SHOW GLOBAL VARIABLES LIKE 'slow_query_log%';"
    mysql_exec "SHOW GLOBAL VARIABLES LIKE 'long_query_time';" ;;

  "Enable slow query log")
    THRESH=$(prompt_input "Long query threshold (seconds)" "2")
    mysql_exec "SET GLOBAL slow_query_log = 'ON';"
    mysql_exec "SET GLOBAL long_query_time = ${THRESH};"
    log_success "Slow query log enabled (>=${THRESH}s)." ;;

  "Analyze table")
    DB=$(prompt_input "Database")
    TABLE=$(prompt_input "Table name")
    mysql_exec_db "$DB" "ANALYZE TABLE \`${TABLE}\`;" ;;

  "Repair table")
    DB=$(prompt_input "Database")
    TABLE=$(prompt_input "Table name")
    mysql_exec_db "$DB" "REPAIR TABLE \`${TABLE}\`;" ;;

  "Show replication status")
    mysql_exec "SHOW SLAVE STATUS\G;" 2>/dev/null || mysql_exec "SHOW REPLICA STATUS\G;" ;;

  "Flush privileges/logs")
    mysql_exec "FLUSH PRIVILEGES;"
    mysqladmin -h "$MYSQL_HOST" -u "$MYSQL_USER" "${MYSQL_PASS_ARG}" flush-logs 2>/dev/null
    log_success "Privileges and logs flushed." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
