#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Telnet Enumeration Module
#
# Usage:
#   ./telnet_enum.sh <TARGET> <TARGET_DIRECTORY>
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

TELNET_DIR="$TARGET_DIR/15_telnet"
mkdir -p "$TELNET_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }

exists() {
    command -v "$1" >/dev/null 2>&1
}

echo -e "${CYAN}"
echo "============================================================"
echo "                   TELNET ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $TELNET_DIR"
echo

# ------------------------------------------------------------
# Port check
# ------------------------------------------------------------

if exists nmap; then

    log "Checking TCP/23..."

    nmap \
        -Pn \
        -n \
        -p 23 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$TELNET_DIR/port_check.txt" \
        2>&1

    ok "Telnet port check saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# Banner collection
# ------------------------------------------------------------

if exists nc; then

    log "Collecting Telnet banner..."

    timeout 8 nc "$TARGET" 23 \
        > "$TELNET_DIR/banner.txt" 2>&1 || true

    ok "Telnet banner saved."

elif exists ncat; then

    log "Collecting Telnet banner..."

    timeout 8 ncat "$TARGET" 23 \
        > "$TELNET_DIR/banner.txt" 2>&1 || true

    ok "Telnet banner saved."

else
    warn "nc/ncat not installed - skipping banner collection."
fi

# ------------------------------------------------------------
# Nmap Telnet enumeration
# ------------------------------------------------------------

if exists nmap; then

    log "Running Nmap Telnet enumeration..."

    nmap \
        -Pn \
        -n \
        -p 23 \
        -sV \
        --script banner,telnet-encryption \
        "$TARGET" \
        -oN "$TELNET_DIR/nmap_telnet.txt" \
        2>&1

    ok "Nmap Telnet results saved."

fi

# ------------------------------------------------------------
# Extract interesting information
# ------------------------------------------------------------

log "Extracting Telnet findings..."

{
    echo "============================================================"
    echo "TELNET FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'Telnet|IAC|encryption|banner|login|username|password|version' \
        "$TELNET_DIR"/*.txt \
        2>/dev/null |
        head -n 100 || true

} > "$TELNET_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$TELNET_DIR/TELNET_SUMMARY.txt"

{
    echo "============================================================"
    echo "                 TELNET ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Port status:"
    grep -E \
        '^23/tcp[[:space:]]+' \
        "$TELNET_DIR/port_check.txt" \
        2>/dev/null || echo "No definitive TCP/23 result."

    echo
    echo "Banner:"
    if [[ -s "$TELNET_DIR/banner.txt" ]]; then
        head -n 20 "$TELNET_DIR/banner.txt"
    else
        echo "No banner captured."
    fi

    echo
    echo "Collected files:"
    find "$TELNET_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Telnet enumeration completed."
ok "Results saved to: $TELNET_DIR"

echo