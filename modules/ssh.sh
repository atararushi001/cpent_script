#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - SSH Enumeration Module
# Usage:
#   ./ssh.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / CPENT exam environments only.
# Enumeration only - no credential brute forcing.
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

SSH_DIR="$TARGET_DIR/09_ssh"
mkdir -p "$SSH_DIR"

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
echo "                    SSH ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $SSH_DIR"
echo

# ------------------------------------------------------------
# SSH banner
# ------------------------------------------------------------

if exists nc; then

    log "Collecting SSH banner..."

    timeout 5 nc "$TARGET" 22 \
        > "$SSH_DIR/banner.txt" 2>&1 || true

    ok "SSH banner saved."

elif exists ncat; then

    log "Collecting SSH banner..."

    timeout 5 ncat "$TARGET" 22 \
        > "$SSH_DIR/banner.txt" 2>&1 || true

    ok "SSH banner saved."

else

    warn "nc/ncat not installed - skipping banner collection."

fi

# ------------------------------------------------------------
# Nmap SSH enumeration
# ------------------------------------------------------------

if exists nmap; then

    log "Running Nmap SSH enumeration..."

    nmap \
        -Pn \
        -n \
        -p 22 \
        -sV \
        --script ssh2-enum-algos,ssh-hostkey \
        "$TARGET" \
        -oN "$SSH_DIR/nmap_ssh.txt" \
        2>&1

    ok "Nmap SSH results saved."

fi

# ------------------------------------------------------------
# SSH client verbose connection
# ------------------------------------------------------------

if exists ssh; then

    log "Collecting SSH client/server negotiation information..."

    timeout 8 ssh \
        -vv \
        -o BatchMode=yes \
        -o ConnectTimeout=5 \
        -o StrictHostKeyChecking=no \
        "$TARGET" \
        exit \
        > "$SSH_DIR/ssh_verbose.txt" 2>&1 || true

    ok "SSH negotiation information saved."

fi

# ------------------------------------------------------------
# Extract version/banner information
# ------------------------------------------------------------

log "Extracting interesting SSH information..."

{
    echo "============================================================"
    echo "SSH VERSION / BANNER"
    echo "============================================================"

    grep -Ei \
        'SSH-[0-9]|OpenSSH|dropbear|libssh|version' \
        "$SSH_DIR/banner.txt" \
        "$SSH_DIR/nmap_ssh.txt" \
        "$SSH_DIR/ssh_verbose.txt" \
        2>/dev/null || true

    echo
    echo "============================================================"
    echo "SSH ALGORITHMS"
    echo "============================================================"

    grep -Ei \
        'kex|host key|cipher|mac|compression' \
        "$SSH_DIR/nmap_ssh.txt" \
        2>/dev/null || true

} > "$SSH_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$SSH_DIR/SSH_SUMMARY.txt"

{
    echo "============================================================"
    echo "                    SSH ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "SSH banner:"
    if [[ -s "$SSH_DIR/banner.txt" ]]; then
        head -n 5 "$SSH_DIR/banner.txt"
    else
        echo "No banner captured."
    fi

    echo
    echo "Detected software:"
    grep -Ei \
        'OpenSSH|Dropbear|libssh|SSH-[0-9]' \
        "$SSH_DIR/nmap_ssh.txt" \
        2>/dev/null | head -n 10 || true

    echo
    echo "Collected files:"
    find "$SSH_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "SSH enumeration completed."
ok "Results saved to: $SSH_DIR"

echo