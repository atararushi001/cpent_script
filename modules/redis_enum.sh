#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Redis Enumeration Module
#
# Usage:
#   ./redis_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no credential brute forcing.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

REDIS_DIR="$TARGET_DIR/34_redis"
mkdir -p "$REDIS_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "                    REDIS ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $REDIS_DIR"
echo

# ------------------------------------------------------------
# Redis service / version detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Enumerating Redis service..."

    nmap \
        -Pn \
        -n \
        -p 6379 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$REDIS_DIR/service.txt" \
        2>&1

    ok "Redis service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# Redis Nmap information
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting Redis information..."

    nmap \
        -Pn \
        -n \
        -p 6379 \
        --script redis-info \
        "$TARGET" \
        -oN "$REDIS_DIR/nmap_redis.txt" \
        2>&1 || true

    ok "Redis Nmap results saved."

fi

# ------------------------------------------------------------
# RESP PING - read-only availability check
# ------------------------------------------------------------

if command -v nc >/dev/null 2>&1; then

    log "Checking Redis RESP availability..."

    printf '*1\r\n$4\r\nPING\r\n' |
        timeout 5 nc "$TARGET" 6379 \
        > "$REDIS_DIR/ping.txt" 2>&1 || true

    ok "Redis PING result saved."

elif command -v ncat >/dev/null 2>&1; then

    log "Checking Redis RESP availability..."

    printf '*1\r\n$4\r\nPING\r\n' |
        timeout 5 ncat "$TARGET" 6379 \
        > "$REDIS_DIR/ping.txt" 2>&1 || true

    ok "Redis PING result saved."

else
    warn "nc/ncat is not installed."
fi

# ------------------------------------------------------------
# Optional redis-cli INFO check
# ------------------------------------------------------------

if command -v redis-cli >/dev/null 2>&1; then

    log "Requesting Redis server INFO..."

    redis-cli \
        -h "$TARGET" \
        -p 6379 \
        --raw \
        --no-auth-warning \
        INFO server \
        > "$REDIS_DIR/info_server.txt" 2>&1 || true

    ok "Redis INFO result saved."

else
    warn "redis-cli is not installed - skipping INFO check."
fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting Redis findings..."

{
    echo "============================================================"
    echo "REDIS FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'Redis|6379|redis_version|redis_mode|os|arch_bits|tcp_port|connected_clients|NOAUTH|WRONGPASS|ERR|PONG' \
        "$REDIS_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$REDIS_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$REDIS_DIR/REDIS_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  REDIS ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Redis service:"
    grep -E \
        '^6379/tcp[[:space:]]+' \
        "$REDIS_DIR/service.txt" \
        2>/dev/null || true

    echo
    echo "Version/server indicators:"
    grep -RhiE \
        'redis_version|redis_mode|os:|arch_bits|tcp_port' \
        "$REDIS_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Authentication indicators:"
    grep -RhiE \
        'NOAUTH|WRONGPASS|authentication|requirepass' \
        "$REDIS_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "PING result:"
    cat "$REDIS_DIR/ping.txt" 2>/dev/null || true

    echo
    echo "Collected files:"
    find "$REDIS_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Redis enumeration completed."
ok "Results saved to: $REDIS_DIR"

echo