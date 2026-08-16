#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - RDP Enumeration Module
#
# Usage:
#   ./rdp_enum.sh <TARGET> <TARGET_DIRECTORY>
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

RDP_DIR="$TARGET_DIR/16_rdp"
mkdir -p "$RDP_DIR"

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
echo "                    RDP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $RDP_DIR"
echo

# ------------------------------------------------------------
# Port / service detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking TCP/3389..."

    nmap \
        -Pn \
        -n \
        -p 3389 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$RDP_DIR/port_check.txt" \
        2>&1

    ok "RDP port check saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# RDP Nmap scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting RDP security information..."

    nmap \
        -Pn \
        -n \
        -p 3389 \
        --script rdp-enum-encryption,rdp-ntlm-info \
        "$TARGET" \
        -oN "$RDP_DIR/nmap_rdp.txt" \
        2>&1

    ok "RDP security information saved."

fi

# ------------------------------------------------------------
# NLA / security indicators
# ------------------------------------------------------------

log "Extracting RDP findings..."

{
    echo "============================================================"
    echo "RDP FINDINGS"
    echo "============================================================"

    grep -RhiE \
        '3389|RDP|Remote Desktop|NLA|CredSSP|TLS|SSL|NTLM|Target_Name|NetBIOS_Domain_Name|Product_Version' \
        "$RDP_DIR"/*.txt \
        2>/dev/null |
        head -n 150 || true

} > "$RDP_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$RDP_DIR/RDP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  RDP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Port status:"
    grep -E \
        '^3389/tcp[[:space:]]+' \
        "$RDP_DIR/port_check.txt" \
        2>/dev/null || echo "No definitive TCP/3389 result."

    echo
    echo "RDP/NTLM indicators:"
    grep -Ei \
        'Target_Name|NetBIOS_Domain_Name|Product_Version|NLA|CredSSP|TLS' \
        "$RDP_DIR/nmap_rdp.txt" \
        2>/dev/null || true

    echo
    echo "Collected files:"
    find "$RDP_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "RDP enumeration completed."
ok "Results saved to: $RDP_DIR"

echo