#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - PostgreSQL Enumeration Module
#
# Usage:
#   ./postgres_enum.sh <TARGET> <TARGET_DIRECTORY>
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

PG_DIR="$TARGET_DIR/33_postgres"
mkdir -p "$PG_DIR"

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
echo "                 POSTGRESQL ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $PG_DIR"
echo

# ------------------------------------------------------------
# Service / version detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Enumerating PostgreSQL service..."

    nmap \
        -Pn \
        -n \
        -p 5432 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$PG_DIR/service.txt" \
        2>&1

    ok "PostgreSQL service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# PostgreSQL Nmap scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting PostgreSQL server information..."

    nmap \
        -Pn \
        -n \
        -p 5432 \
        --script pgsql-info \
        "$TARGET" \
        -oN "$PG_DIR/nmap_postgres.txt" \
        2>&1 || true

    ok "PostgreSQL Nmap results saved."

fi

# ------------------------------------------------------------
# Optional psql connectivity check
# No credentials are guessed.
# ------------------------------------------------------------

if command -v psql >/dev/null 2>&1; then

    log "Testing PostgreSQL client connectivity without credentials..."

    PSQL_TEST=$(
        PGPASSWORD='' \
        psql \
            -h "$TARGET" \
            -p 5432 \
            -U postgres \
            -d postgres \
            -w \
            -tAc "SELECT version();" \
            2>&1
    ) || true

    printf '%s\n' "$PSQL_TEST" > "$PG_DIR/psql_unauthenticated.txt"

    ok "PostgreSQL client check saved."

else
    warn "psql is not installed - skipping client check."
fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting PostgreSQL findings..."

{
    echo "============================================================"
    echo "POSTGRESQL FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'PostgreSQL|5432|version|authentication|SCRAM|MD5|SSL|FATAL|password authentication failed|no pg_hba' \
        "$PG_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$PG_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$PG_DIR/POSTGRES_SUMMARY.txt"

{
    echo "============================================================"
    echo "              POSTGRESQL ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "PostgreSQL service:"
    grep -E \
        '^5432/tcp[[:space:]]+' \
        "$PG_DIR/service.txt" \
        2>/dev/null || true

    echo
    echo "Version indicators:"
    grep -RhiE \
        'PostgreSQL|version' \
        "$PG_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Authentication/connection indicators:"
    grep -RhiE \
        'SCRAM|MD5|SSL|FATAL|authentication failed|pg_hba' \
        "$PG_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Collected files:"
    find "$PG_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "PostgreSQL enumeration completed."
ok "Results saved to: $PG_DIR"

echo