#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - MySQL / MariaDB Enumeration Module
#
# Usage:
#   ./mysql_enum.sh <TARGET> <TARGET_DIRECTORY>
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

MYSQL_DIR="$TARGET_DIR/31_mysql"
mkdir -p "$MYSQL_DIR"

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
echo "                MYSQL / MARIADB ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $MYSQL_DIR"
echo

# ------------------------------------------------------------
# Service / version detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Enumerating MySQL/MariaDB service..."

    nmap \
        -Pn \
        -n \
        -p 3306 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$MYSQL_DIR/service.txt" \
        2>&1

    ok "MySQL/MariaDB service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# MySQL-specific Nmap information
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting MySQL server information..."

    nmap \
        -Pn \
        -n \
        -p 3306 \
        --script mysql-info \
        "$TARGET" \
        -oN "$MYSQL_DIR/nmap_mysql.txt" \
        2>&1

    ok "MySQL Nmap results saved."

fi

# ------------------------------------------------------------
# Banner using netcat
# ------------------------------------------------------------

if command -v nc >/dev/null 2>&1; then

    log "Collecting MySQL banner..."

    timeout 5 nc "$TARGET" 3306 \
        > "$MYSQL_DIR/banner.txt" 2>&1 || true

    ok "MySQL banner saved."

elif command -v ncat >/dev/null 2>&1; then

    log "Collecting MySQL banner..."

    timeout 5 ncat "$TARGET" 3306 \
        > "$MYSQL_DIR/banner.txt" 2>&1 || true

    ok "MySQL banner saved."

else
    warn "nc/ncat is not installed."
fi

# ------------------------------------------------------------
# Optional local client check
# No password guessing is performed.
# ------------------------------------------------------------

if command -v mysql >/dev/null 2>&1; then

    log "Testing whether the server accepts an unauthenticated client connection..."

    mysql \
        --connect-timeout=5 \
        -h "$TARGET" \
        -u root \
        --batch \
        --skip-column-names \
        -e "SELECT VERSION();" \
        > "$MYSQL_DIR/unauthenticated_client.txt" 2>&1 || true

    ok "Unauthenticated client check saved."

else
    warn "mysql client is not installed - skipping client check."
fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting MySQL findings..."

{
    echo "============================================================"
    echo "MYSQL / MARIADB FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'MySQL|MariaDB|mariadb|version|protocol|authentication|caching_sha2|mysql_native_password|3306|Access denied|ERROR' \
        "$MYSQL_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$MYSQL_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$MYSQL_DIR/MYSQL_SUMMARY.txt"

{
    echo "============================================================"
    echo "             MYSQL / MARIADB ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Service:"
    grep -E \
        '^3306/tcp[[:space:]]+' \
        "$MYSQL_DIR/service.txt" \
        2>/dev/null || true

    echo
    echo "Version indicators:"
    grep -RhiE \
        'MySQL|MariaDB|version' \
        "$MYSQL_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Authentication/connection indicators:"
    grep -RhiE \
        'Access denied|authentication|caching_sha2|mysql_native_password' \
        "$MYSQL_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Collected files:"
    find "$MYSQL_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "MySQL/MariaDB enumeration completed."
ok "Results saved to: $MYSQL_DIR"

echo