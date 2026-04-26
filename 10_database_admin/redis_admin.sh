#!/usr/bin/env bash
# =============================================================================
# redis_admin.sh — Redis server info, key management, and diagnostics
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

check_deps redis-cli

log_header "Redis Admin"

REDIS_HOST=$(prompt_input "Redis host" "127.0.0.1")
REDIS_PORT=$(prompt_input "Redis port" "6379")
REDIS_PASS=$(prompt_secret "Redis password (leave blank if none)")
REDIS_AUTH=""
[[ -n "$REDIS_PASS" ]] && REDIS_AUTH="-a $REDIS_PASS"

redis() {
  redis-cli -h "$REDIS_HOST" -p "$REDIS_PORT" $REDIS_AUTH "$@" 2>/dev/null
}

ACTION=$(menu "Redis Admin" \
  "Server info and stats" \
  "List databases and key counts" \
  "Search keys by pattern" \
  "Get key value" \
  "Delete key(s)" \
  "Flush a database" \
  "Memory analysis" \
  "Show slow log" \
  "Monitor live commands" \
  "Set config value")

case "$ACTION" in
  "Server info and stats")
    redis INFO server | grep -E "redis_version|os:|uptime|port|maxmemory"
    separator
    redis INFO stats | grep -E "total_commands|instantaneous_ops|total_connections|evicted_keys|keyspace_hits|keyspace_misses" ;;

  "List databases and key counts")
    redis INFO keyspace ;;

  "Search keys by pattern")
    DB=$(prompt_input "Database number" "0")
    PATTERN=$(prompt_input "Pattern (e.g. user:*, session:*)" "*")
    redis -n "$DB" KEYS "$PATTERN" | head -50 | nl ;;

  "Get key value")
    DB=$(prompt_input "Database number" "0")
    KEY=$(prompt_input "Key name")
    TYPE=$(redis -n "$DB" TYPE "$KEY")
    echo -e "  Type: ${BOLD}$TYPE${RESET}"
    case "$TYPE" in
      string) redis -n "$DB" GET "$KEY" ;;
      list)   redis -n "$DB" LRANGE "$KEY" 0 -1 ;;
      hash)   redis -n "$DB" HGETALL "$KEY" ;;
      set)    redis -n "$DB" SMEMBERS "$KEY" ;;
      zset)   redis -n "$DB" ZRANGE "$KEY" 0 -1 WITHSCORES ;;
    esac ;;

  "Delete key(s)")
    DB=$(prompt_input "Database number" "0")
    PATTERN=$(prompt_input "Key or pattern (e.g. session:*, user:123)")
    KEYS=$(redis -n "$DB" KEYS "$PATTERN")
    COUNT=$(echo "$KEYS" | grep -c . || echo 0)
    echo "$KEYS" | head -20 | sed 's/^/  /'
    confirm "Delete $COUNT key(s) matching '$PATTERN'?" "n" || exit 0
    echo "$KEYS" | xargs redis -n "$DB" DEL 2>/dev/null
    log_success "$COUNT key(s) deleted." ;;

  "Flush a database")
    DB=$(prompt_input "Database number to flush (ALL=all dbs)" "0")
    log_warn "This will delete all keys in ${DB}!"
    confirm "Flush db $DB?" "n" || exit 0
    if [[ "$DB" == "ALL" ]]; then
      redis FLUSHALL && log_success "ALL databases flushed."
    else
      redis -n "$DB" FLUSHDB && log_success "Database $DB flushed."
    fi ;;

  "Memory analysis")
    redis MEMORY USAGE "$(redis KEYS '*' | head -1)" 2>/dev/null || true
    redis INFO memory | grep -E "used_memory_human|mem_fragmentation|maxmemory_human|eviction_policy" ;;

  "Show slow log")
    THRESHOLD=$(prompt_input "Slow log threshold in microseconds" "10000")
    redis CONFIG SET slowlog-log-slower-than "$THRESHOLD" 2>/dev/null || true
    redis SLOWLOG GET 10 ;;

  "Monitor live commands")
    log_info "Press Ctrl+C to stop monitoring."
    redis MONITOR ;;

  "Set config value")
    redis CONFIG GET "*" 2>/dev/null | head -40 | paste - -
    KEY=$(prompt_input "Config key to set")
    VALUE=$(prompt_input "Value")
    redis CONFIG SET "$KEY" "$VALUE" && log_success "Config '$KEY' set to '$VALUE'." ;;

  exit) log_info "Aborted."; exit 0 ;;
esac
