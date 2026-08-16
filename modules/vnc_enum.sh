#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - VNC Enumeration Module
#
# Usage:
#   ./vnc_enum.sh <TARGET> <TARGET_DIRECTORY>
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

VNC_DIR="$TARGET_DIR/18_vnc"
mkdir -p "$VNC_DIR"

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
echo "                    VNC ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $VNC_DIR"
echo

# ------------------------------------------------------------
# Common VNC ports
# 5900 + display number, plus 5800 web interface
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking common VNC ports..."

    nmap \
        -Pn \
        -n \
        -p 5800,5801,5900,5901,5902,5903,5904,5905 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$VNC_DIR/port_check.txt" \
        2>&1

    ok "VNC port check saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# VNC Nmap enumeration
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running VNC enumeration..."

    nmap \
        -Pn \
        -n \
        -p 5800,5801,5900,5901,5902,5903,5904,5905 \
        -sV \
        --script vnc-info \
        "$TARGET" \
        -oN "$VNC_DIR/nmap_vnc.txt" \
        2>&1

    ok "Nmap VNC results saved."

fi

# ------------------------------------------------------------
# VNC banner with netcat
# ------------------------------------------------------------

if command -v nc >/dev/null 2>&1; then

    log "Collecting VNC protocol banners..."

    {
        for PORT in 5900 5901 5902 5903 5904 5905; do
            echo "============================================================"
            echo "PORT: $PORT"
            echo "============================================================"

            timeout 5 nc "$TARGET" "$PORT" 2>/dev/null || true

            echo
        done
    } > "$VNC_DIR/banners.txt"

    ok "VNC banners saved."

else
    warn "nc is not installed - skipping banner collection."
fi

# ------------------------------------------------------------
# HTTP VNC interface
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Checking common VNC HTTP interfaces..."

    {
        for PORT in 5800 5801; do
            echo "============================================================"
            echo "HTTP PORT: $PORT"
            echo "============================================================"

            curl \
                -sS \
                -i \
                --max-time 5 \
                "http://$TARGET:$PORT/" || true

            echo
        done
    } > "$VNC_DIR/http_interfaces.txt" 2>&1

    ok "VNC HTTP interface checks saved."

fi

# ------------------------------------------------------------
# Extract interesting information
# ------------------------------------------------------------

log "Extracting VNC findings..."

{
    echo "============================================================"
    echo "VNC FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'VNC|RFB|protocol|version|authentication|security type|5900|5800' \
        "$VNC_DIR"/*.txt \
        2>/dev/null |
        head -n 150 || true

} > "$VNC_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$VNC_DIR/VNC_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  VNC ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Detected VNC-related services:"
    grep -E \
        '^[0-9]+/(tcp|udp)[[:space:]]+open' \
        "$VNC_DIR/port_check.txt" \
        2>/dev/null || echo "No definitive VNC service result."

    echo
    echo "VNC protocol/security indicators:"
    grep -RhiE \
        'RFB|protocol|security type|authentication|VNC' \
        "$VNC_DIR"/*.txt \
        2>/dev/null |
        head -n 60 || true

    echo
    echo "Collected files:"
    find "$VNC_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "VNC enumeration completed."
ok "Results saved to: $VNC_DIR"

echo