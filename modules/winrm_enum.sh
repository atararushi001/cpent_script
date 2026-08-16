#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - WinRM Enumeration Module
#
# Usage:
#   ./winrm_enum.sh <TARGET> <TARGET_DIRECTORY>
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

WINRM_DIR="$TARGET_DIR/17_winrm"
mkdir -p "$WINRM_DIR"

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
echo "                   WINRM ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WINRM_DIR"
echo

# ------------------------------------------------------------
# Port / service detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking WinRM ports..."

    nmap \
        -Pn \
        -n \
        -p 5985,5986 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$WINRM_DIR/port_check.txt" \
        2>&1

    ok "WinRM port check saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# HTTP headers for WinRM listeners
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Checking HTTP WinRM listener..."

    curl \
        -sS \
        -i \
        --max-time 8 \
        "http://$TARGET:5985/wsman" \
        > "$WINRM_DIR/http_5985.txt" 2>&1 || true

    log "Checking HTTPS WinRM listener..."

    curl \
        -k \
        -sS \
        -i \
        --max-time 8 \
        "https://$TARGET:5986/wsman" \
        > "$WINRM_DIR/https_5986.txt" 2>&1 || true

    ok "WinRM listener responses saved."

fi

# ------------------------------------------------------------
# Nmap WinRM information
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running Nmap WinRM enumeration..."

    nmap \
        -Pn \
        -n \
        -p 5985,5986 \
        -sV \
        --script http-title,http-headers \
        "$TARGET" \
        -oN "$WINRM_DIR/nmap_winrm.txt" \
        2>&1

    ok "Nmap WinRM results saved."

fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting WinRM findings..."

{
    echo "============================================================"
    echo "WINRM FINDINGS"
    echo "============================================================"

    grep -RhiE \
        '5985|5986|WinRM|WSMAN|Microsoft-HTTPAPI|WWW-Authenticate|Negotiate|NTLM|Kerberos|Server:' \
        "$WINRM_DIR"/*.txt \
        2>/dev/null |
        head -n 150 || true

} > "$WINRM_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WINRM_DIR/WINRM_SUMMARY.txt"

{
    echo "============================================================"
    echo "                 WINRM ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Port status:"
    grep -E \
        '^598[56]/tcp[[:space:]]+' \
        "$WINRM_DIR/port_check.txt" \
        2>/dev/null || echo "No definitive WinRM port result."

    echo
    echo "Authentication/server indicators:"
    grep -RhiE \
        'WWW-Authenticate|Negotiate|NTLM|Kerberos|Microsoft-HTTPAPI|Server:' \
        "$WINRM_DIR"/*.txt \
        2>/dev/null |
        head -n 50 || true

    echo
    echo "Collected files:"
    find "$WINRM_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "WinRM enumeration completed."
ok "Results saved to: $WINRM_DIR"

echo