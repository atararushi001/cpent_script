#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Database Enumeration
#
# Usage:
#   ./db_enum.sh <TARGET> <TARGET_DIRECTORY>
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

DB_DIR="$TARGET_DIR/13_database"
mkdir -p "$DB_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log() {
    echo -e "${BLUE}[*]${NC} $1"
}

ok() {
    echo -e "${GREEN}[+]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[!]${NC} $1"
}

exists() {
    command -v "$1" >/dev/null 2>&1
}

echo -e "${CYAN}"
echo "============================================================"
echo "                 DATABASE ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $DB_DIR"
echo

# ------------------------------------------------------------
# MSSQL - 1433
# ------------------------------------------------------------

if exists nmap; then

    log "Checking MSSQL..."

    nmap \
        -Pn \
        -n \
        -p 1433 \
        -sV \
        --script ms-sql-info \
        "$TARGET" \
        -oN "$DB_DIR/mssql.txt" \
        2>&1

    ok "MSSQL enumeration completed."

fi

# ------------------------------------------------------------
# MySQL / MariaDB - 3306
# ------------------------------------------------------------

if exists nmap; then

    log "Checking MySQL/MariaDB..."

    nmap \
        -Pn \
        -n \
        -p 3306 \
        -sV \
        --script mysql-info \
        "$TARGET" \
        -oN "$DB_DIR/mysql.txt" \
        2>&1

    ok "MySQL/MariaDB enumeration completed."

fi

# ------------------------------------------------------------
# PostgreSQL - 5432
# ------------------------------------------------------------

if exists nmap; then

    log "Checking PostgreSQL..."

    nmap \
        -Pn \
        -n \
        -p 5432 \
        -sV \
        "$TARGET" \
        -oN "$DB_DIR/postgresql.txt" \
        2>&1

    ok "PostgreSQL enumeration completed."

fi

# ------------------------------------------------------------
# Redis - 6379
# ------------------------------------------------------------

if exists nmap; then

    log "Checking Redis..."

    nmap \
        -Pn \
        -n \
        -p 6379 \
        -sV \
        "$TARGET" \
        -oN "$DB_DIR/redis.txt" \
        2>&1

    ok "Redis enumeration completed."

fi

# ------------------------------------------------------------
# Generic database service scan
# ------------------------------------------------------------

if exists nmap; then

    log "Running combined database service scan..."

    nmap \
        -Pn \
        -n \
        -p 1433,3306,5432,6379 \
        -sV \
        "$TARGET" \
        -oN "$DB_DIR/database_services.txt" \
        2>&1

fi

# ------------------------------------------------------------
# Extract interesting information
# ------------------------------------------------------------

log "Extracting database findings..."

{
    echo "============================================================"
    echo "DATABASE FINDINGS"
    echo "============================================================"

    grep -Ei \
        'open|Microsoft SQL|MSSQL|MySQL|MariaDB|PostgreSQL|Redis|version|authentication' \
        "$DB_DIR"/*.txt \
        2>/dev/null |
        head -n 100 || true

} > "$DB_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$DB_DIR/DATABASE_SUMMARY.txt"

{
    echo "============================================================"
    echo "                 DATABASE ENUMERATION SUMMARY"
    echo "============================================================"

    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Detected database services:"

    if [[ -f "$DB_DIR/database_services.txt" ]]; then
        grep -E \
            '^[0-9]+/tcp[[:space:]]+open' \
            "$DB_DIR/database_services.txt" \
            2>/dev/null || true
    else
        echo "No database service scan available."
    fi

    echo
    echo "Service-specific results:"

    for file in \
        mssql.txt \
        mysql.txt \
        postgresql.txt \
        redis.txt
    do
        if [[ -f "$DB_DIR/$file" ]]; then
            echo "[+] $file"
        fi
    done

    echo
    echo "Collected files:"
    find "$DB_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Database enumeration completed."
ok "Results saved to: $DB_DIR"

echo