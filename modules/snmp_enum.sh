#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - SNMP Enumeration Module
#
# Usage:
#   ./snmp_enum.sh <TARGET> <TARGET_DIRECTORY>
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

SNMP_DIR="$TARGET_DIR/14_snmp"
mkdir -p "$SNMP_DIR"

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
echo "                    SNMP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $SNMP_DIR"
echo

# ------------------------------------------------------------
# Check SNMP port
# ------------------------------------------------------------

if exists nmap; then

    log "Checking UDP/161..."

    nmap \
        -Pn \
        -n \
        -sU \
        -p 161 \
        -sV \
        "$TARGET" \
        -oN "$SNMP_DIR/port_check.txt" \
        2>&1

    ok "SNMP port check saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# snmpget
# ------------------------------------------------------------

if exists snmpget; then

    log "Testing standard SNMP read access..."

    snmpget \
        -v2c \
        -c public \
        -t 2 \
        -r 1 \
        "$TARGET" \
        1.3.6.1.2.1.1.1.0 \
        > "$SNMP_DIR/snmpget.txt" 2>&1 || true

    if grep -qiE 'STRING|Timeticks|INTEGER|OID' "$SNMP_DIR/snmpget.txt"; then
        ok "SNMP response received with the standard read community."
    else
        warn "No SNMP response using the standard read community."
    fi

else
    warn "snmpget is not installed."
fi

# ------------------------------------------------------------
# snmpwalk
# ------------------------------------------------------------

if exists snmpwalk; then

    log "Walking standard SNMP system tree..."

    snmpwalk \
        -v2c \
        -c public \
        -t 2 \
        -r 1 \
        "$TARGET" \
        1.3.6.1.2.1.1 \
        > "$SNMP_DIR/system_walk.txt" 2>&1 || true

    ok "SNMP system information saved."

    log "Walking interface information..."

    snmpwalk \
        -v2c \
        -c public \
        -t 2 \
        -r 1 \
        "$TARGET" \
        1.3.6.1.2.1.2 \
        > "$SNMP_DIR/interfaces.txt" 2>&1 || true

    log "Walking host information..."

    snmpwalk \
        -v2c \
        -c public \
        -t 2 \
        -r 1 \
        "$TARGET" \
        1.3.6.1.2.1.25 \
        > "$SNMP_DIR/host_resources.txt" 2>&1 || true

    ok "SNMP enumeration completed."

else
    warn "snmpwalk is not installed."
fi

# ------------------------------------------------------------
# Nmap SNMP scripts
# ------------------------------------------------------------

if exists nmap; then

    log "Running Nmap SNMP enumeration..."

    nmap \
        -Pn \
        -n \
        -sU \
        -p 161 \
        --script snmp-info,snmp-sysdescr,snmp-interfaces \
        "$TARGET" \
        -oN "$SNMP_DIR/nmap_snmp.txt" \
        2>&1

    ok "Nmap SNMP results saved."

fi

# ------------------------------------------------------------
# Extract interesting information
# ------------------------------------------------------------

log "Extracting SNMP findings..."

{
    echo "============================================================"
    echo "SNMP FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'sysDescr|sysName|sysLocation|sysContact|interface|ifDescr|hostname|Linux|Windows|Cisco|Juniper|STRING|INTEGER' \
        "$SNMP_DIR"/*.txt \
        2>/dev/null |
        head -n 100 || true

} > "$SNMP_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$SNMP_DIR/SNMP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                 SNMP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "SNMP port status:"
    grep -E \
        '^161/udp[[:space:]]+' \
        "$SNMP_DIR/port_check.txt" \
        2>/dev/null || echo "No definitive UDP/161 result."

    echo
    echo "SNMP response:"
    if [[ -s "$SNMP_DIR/snmpget.txt" ]]; then
        cat "$SNMP_DIR/snmpget.txt"
    else
        echo "No response recorded."
    fi

    echo
    echo "System information:"
    if [[ -f "$SNMP_DIR/system_walk.txt" ]]; then
        head -n 50 "$SNMP_DIR/system_walk.txt"
    fi

    echo
    echo "Collected files:"
    find "$SNMP_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "SNMP enumeration completed."
ok "Results saved to: $SNMP_DIR"

echo