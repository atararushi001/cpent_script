#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - RPC Enumeration Module
#
# Usage:
#   ./rpc_enum.sh <TARGET> <TARGET_DIRECTORY>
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

RPC_DIR="$TARGET_DIR/30_rpc"
mkdir -p "$RPC_DIR"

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
echo "                     RPC ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $RPC_DIR"
echo

# ------------------------------------------------------------
# Portmapper / RPC service detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking RPC-related ports..."

    nmap \
        -Pn \
        -n \
        -p 111 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$RPC_DIR/port_check.txt" \
        2>&1

    ok "RPC port check saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# rpcinfo
# ------------------------------------------------------------

if command -v rpcinfo >/dev/null 2>&1; then

    log "Enumerating RPC programs..."

    rpcinfo \
        -p "$TARGET" \
        > "$RPC_DIR/rpcinfo.txt" 2>&1 || true

    ok "RPC program information saved."

else
    warn "rpcinfo is not installed."
fi

# ------------------------------------------------------------
# Nmap RPC scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running Nmap RPC enumeration..."

    nmap \
        -Pn \
        -n \
        -p 111 \
        --script rpcinfo \
        "$TARGET" \
        -oN "$RPC_DIR/nmap_rpc.txt" \
        2>&1

    ok "Nmap RPC results saved."

fi

# ------------------------------------------------------------
# Extract RPC program numbers
# ------------------------------------------------------------

log "Extracting RPC findings..."

{
    echo "============================================================"
    echo "RPC FINDINGS"
    echo "============================================================"

    cat "$RPC_DIR/rpcinfo.txt" 2>/dev/null || true

    echo
    grep -RhiE \
        'rpcbind|portmapper|mountd|nfs|nlockmgr|status|rquotad|100003|100005|100021|100024' \
        "$RPC_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$RPC_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$RPC_DIR/RPC_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  RPC ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Portmapper status:"
    grep -E \
        '^111/tcp[[:space:]]+' \
        "$RPC_DIR/port_check.txt" \
        2>/dev/null || echo "No definitive TCP/111 result."

    echo
    echo "RPC programs:"
    if [[ -f "$RPC_DIR/rpcinfo.txt" ]]; then
        cat "$RPC_DIR/rpcinfo.txt"
    else
        echo "No rpcinfo result."
    fi

    echo
    echo "Important RPC services:"
    grep -Ei \
        'mountd|nfs|nlockmgr|status|rquotad|rpcbind|portmapper' \
        "$RPC_DIR"/*.txt \
        2>/dev/null |
        head -n 100 || true

    echo
    echo "Collected files:"
    find "$RPC_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "RPC enumeration completed."
ok "Results saved to: $RPC_DIR"

echo