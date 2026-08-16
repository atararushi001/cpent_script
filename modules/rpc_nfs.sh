#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - RPC / NFS Enumeration Module
# Usage:
#   ./rpc_nfs.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / CPENT exam environments only.
# Enumeration only - no exploitation.
# ============================================================

set -u

TARGET="${1:-}"
TARGET_DIR="${2:-}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

RPC_DIR="$TARGET_DIR/05_rpc_nfs"
mkdir -p "$RPC_DIR"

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
echo "                 RPC / NFS ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $RPC_DIR"
echo

# ------------------------------------------------------------
# rpcinfo
# ------------------------------------------------------------

if exists rpcinfo; then

    log "Enumerating RPC services..."

    rpcinfo -p "$TARGET" \
        > "$RPC_DIR/rpcinfo.txt" 2>&1

    ok "RPC information saved."

    echo
    echo "Detected RPC services:"
    cat "$RPC_DIR/rpcinfo.txt"

else

    warn "rpcinfo is not installed."

fi

# ------------------------------------------------------------
# showmount
# ------------------------------------------------------------

if exists showmount; then

    log "Enumerating NFS exports..."

    showmount -e "$TARGET" \
        > "$RPC_DIR/showmount.txt" 2>&1

    ok "NFS export information saved."

    echo
    echo "NFS exports:"
    cat "$RPC_DIR/showmount.txt"

else

    warn "showmount is not installed."

fi

# ------------------------------------------------------------
# NFS information with Nmap
# ------------------------------------------------------------

if exists nmap; then

    log "Running Nmap RPC/NFS enumeration..."

    nmap \
        -Pn \
        -n \
        -p 111,2049 \
        --script rpcinfo,nfs-showmount,nfs-ls,nfs-statfs \
        "$TARGET" \
        -oN "$RPC_DIR/nmap_rpc_nfs.txt" \
        2>&1

    ok "Nmap RPC/NFS results saved."

fi

# ------------------------------------------------------------
# Check NFS port
# ------------------------------------------------------------

if exists nc; then

    log "Checking common RPC/NFS ports..."

    {
        echo "============================================================"
        echo "PORT CONNECTIVITY"
        echo "============================================================"

        for port in 111 2049; do
            if nc -z -w 3 "$TARGET" "$port" >/dev/null 2>&1; then
                echo "[+] TCP $port is reachable"
            else
                echo "[-] TCP $port is not reachable"
            fi
        done

    } > "$RPC_DIR/port_check.txt"

    cat "$RPC_DIR/port_check.txt"

fi

# ------------------------------------------------------------
# Look for no_root_squash in collected output
# ------------------------------------------------------------

log "Checking collected results for interesting NFS options..."

grep -RniE \
    'no_root_squash|root_squash|rw[[:space:]]|ro[[:space:]]' \
    "$RPC_DIR" \
    > "$RPC_DIR/nfs_permissions.txt" 2>/dev/null || true

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$RPC_DIR/RPC_NFS_SUMMARY.txt"

{
    echo "============================================================"
    echo "                 RPC / NFS SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "RPC services:"
    if [[ -f "$RPC_DIR/rpcinfo.txt" ]]; then
        cat "$RPC_DIR/rpcinfo.txt"
    else
        echo "No rpcinfo output."
    fi

    echo
    echo "NFS exports:"
    if [[ -f "$RPC_DIR/showmount.txt" ]]; then
        cat "$RPC_DIR/showmount.txt"
    else
        echo "No showmount output."
    fi

    echo
    echo "Potential NFS permission indicators:"
    if [[ -s "$RPC_DIR/nfs_permissions.txt" ]]; then
        cat "$RPC_DIR/nfs_permissions.txt"
    else
        echo "None found in collected output."
    fi

    echo
    echo "Collected files:"
    find "$RPC_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "RPC/NFS enumeration completed."
ok "Results saved to: $RPC_DIR"

echo