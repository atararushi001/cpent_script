#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - NFS Enumeration Module
#
# Usage:
#   ./nfs_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no mounting or exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

NFS_DIR="$TARGET_DIR/23_nfs"
mkdir -p "$NFS_DIR"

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
echo "                     NFS ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $NFS_DIR"
echo

# ------------------------------------------------------------
# RPC / NFS ports
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking NFS/RPC ports..."

    nmap \
        -Pn \
        -n \
        -p 111,2049 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$NFS_DIR/ports.txt" \
        2>&1

    ok "NFS/RPC port check saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# showmount
# ------------------------------------------------------------

if command -v showmount >/dev/null 2>&1; then

    log "Enumerating exported NFS shares..."

    showmount \
        -e "$TARGET" \
        > "$NFS_DIR/showmount.txt" 2>&1 || true

    ok "NFS export information saved."

else
    warn "showmount is not installed."
fi

# ------------------------------------------------------------
# Nmap NFS scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running Nmap NFS enumeration..."

    nmap \
        -Pn \
        -n \
        -p 111,2049 \
        --script nfs-showmount,nfs-ls,nfs-statfs \
        "$TARGET" \
        -oN "$NFS_DIR/nmap_nfs.txt" \
        2>&1

    ok "Nmap NFS results saved."

fi

# ------------------------------------------------------------
# rpcinfo
# ------------------------------------------------------------

if command -v rpcinfo >/dev/null 2>&1; then

    log "Enumerating RPC programs..."

    rpcinfo \
        -p "$TARGET" \
        > "$NFS_DIR/rpcinfo.txt" 2>&1 || true

    ok "RPC program list saved."

else
    warn "rpcinfo is not installed."
fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting NFS findings..."

{
    echo "============================================================"
    echo "NFS FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'nfs|2049|111|export|mountd|no_root_squash|root_squash|rw|ro|vers|NFSv' \
        "$NFS_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$NFS_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$NFS_DIR/NFS_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  NFS ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "NFS exports:"
    if [[ -f "$NFS_DIR/showmount.txt" ]]; then
        cat "$NFS_DIR/showmount.txt"
    else
        echo "No showmount result."
    fi

    echo
    echo "RPC programs:"
    if [[ -f "$NFS_DIR/rpcinfo.txt" ]]; then
        cat "$NFS_DIR/rpcinfo.txt"
    else
        echo "No rpcinfo result."
    fi

    echo
    echo "NFS permission/configuration indicators:"
    grep -RhiE \
        'no_root_squash|root_squash|rw[[:space:]]|ro[[:space:]]' \
        "$NFS_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Collected files:"
    find "$NFS_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "NFS enumeration completed."
ok "Results saved to: $NFS_DIR"

echo