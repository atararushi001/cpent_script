#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - MSSQL Enumeration Module
#
# Usage:
#   ./mssql_enum.sh <TARGET> <TARGET_DIRECTORY>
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

MSSQL_DIR="$TARGET_DIR/32_mssql"
mkdir -p "$MSSQL_DIR"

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
echo "                    MSSQL ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $MSSQL_DIR"
echo

# ------------------------------------------------------------
# MSSQL service / version detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Enumerating MSSQL service..."

    nmap \
        -Pn \
        -n \
        -p 1433,1434 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$MSSQL_DIR/service.txt" \
        2>&1

    ok "MSSQL service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# MSSQL-specific Nmap scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting MSSQL server information..."

    nmap \
        -Pn \
        -n \
        -p 1433,1434 \
        --script ms-sql-info,ms-sql-ntlm-info \
        "$TARGET" \
        -oN "$MSSQL_DIR/nmap_mssql.txt" \
        2>&1 || true

    ok "MSSQL Nmap results saved."

fi

# ------------------------------------------------------------
# UDP SQL Browser
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking SQL Server Browser over UDP/1434..."

    nmap \
        -Pn \
        -n \
        -sU \
        -p 1434 \
        -sV \
        "$TARGET" \
        -oN "$MSSQL_DIR/sql_browser.txt" \
        2>&1 || true

    ok "SQL Browser results saved."

fi

# ------------------------------------------------------------
# Optional sqlcmd connectivity check
# No credentials are guessed.
# ------------------------------------------------------------

if command -v sqlcmd >/dev/null 2>&1; then

    log "Testing SQL Server client connectivity without credentials..."

    sqlcmd \
        -S "$TARGET" \
        -l 5 \
        -Q "SELECT @@VERSION;" \
        > "$MSSQL_DIR/sqlcmd_unauthenticated.txt" 2>&1 || true

    ok "sqlcmd connectivity result saved."

else
    warn "sqlcmd is not installed - skipping client check."
fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting MSSQL findings..."

{
    echo "============================================================"
    echo "MSSQL FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'Microsoft SQL Server|MSSQL|SQL Server|1433|1434|instance|domain|NTLM|version|Browser|ERROR|Login failed' \
        "$MSSQL_DIR"/*.txt \
        2>/dev/null |
        head -n 250 || true

} > "$MSSQL_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$MSSQL_DIR/MSSQL_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  MSSQL ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "MSSQL services:"
    grep -E \
        '^(1433|1434)/(tcp|udp)[[:space:]]+' \
        "$MSSQL_DIR"/*.txt \
        2>/dev/null || true

    echo
    echo "Version/instance/domain indicators:"
    grep -RhiE \
        'Microsoft SQL Server|MSSQL|instance|domain|version|SQL Server' \
        "$MSSQL_DIR"/*.txt \
        2>/dev/null |
        head -n 100 || true

    echo
    echo "Authentication/connection indicators:"
    grep -RhiE \
        'NTLM|Login failed|authentication|ERROR' \
        "$MSSQL_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Collected files:"
    find "$MSSQL_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "MSSQL enumeration completed."
ok "Results saved to: $MSSQL_DIR"

echo