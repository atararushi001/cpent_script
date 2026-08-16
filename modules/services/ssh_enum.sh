#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - SSH Enumeration Module
#
# Usage:
#   ./ssh_enum.sh <TARGET> <TARGET_DIRECTORY>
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

SSH_DIR="$TARGET_DIR/25_ssh"
mkdir -p "$SSH_DIR"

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
echo "                     SSH ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $SSH_DIR"
echo

# ------------------------------------------------------------
# SSH service/version
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Enumerating SSH service..."

    nmap \
        -Pn \
        -n \
        -p 22 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$SSH_DIR/service.txt" \
        2>&1

    ok "SSH service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# SSH algorithms / host-key information
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking SSH algorithms and host keys..."

    nmap \
        -Pn \
        -n \
        -p 22 \
        --script ssh2-enum-algos,ssh-hostkey \
        "$TARGET" \
        -oN "$SSH_DIR/security.txt" \
        2>&1

    ok "SSH security information saved."

fi

# ------------------------------------------------------------
# SSH banner
# ------------------------------------------------------------

if command -v nc >/dev/null 2>&1; then

    log "Collecting SSH banner..."

    timeout 5 nc "$TARGET" 22 \
        > "$SSH_DIR/banner.txt" 2>&1 || true

    ok "SSH banner saved."

elif command -v ncat >/dev/null 2>&1; then

    log "Collecting SSH banner..."

    timeout 5 ncat "$TARGET" 22 \
        > "$SSH_DIR/banner.txt" 2>&1 || true

    ok "SSH banner saved."

else
    warn "nc/ncat is not installed."
fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting SSH findings..."

{
    echo "============================================================"
    echo "SSH FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'OpenSSH|Dropbear|SSH-[0-9]|kex|cipher|MAC|host key|ssh-rsa|ssh-dss|chacha|aes|ecdsa|ed25519' \
        "$SSH_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$SSH_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$SSH_DIR/SSH_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  SSH ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "SSH service:"
    grep -E \
        '^22/tcp[[:space:]]+' \
        "$SSH_DIR/service.txt" \
        2>/dev/null || true

    echo
    echo "Banner:"
    cat "$SSH_DIR/banner.txt" 2>/dev/null || true

    echo
    echo "Algorithms/security:"
    grep -Ei \
        'kex|cipher|MAC|host key|ssh-rsa|ssh-dss|chacha|aes|ecdsa|ed25519' \
        "$SSH_DIR/security.txt" \
        2>/dev/null |
        head -n 100 || true

    echo
    echo "Collected files:"
    find "$SSH_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "SSH enumeration completed."
ok "Results saved to: $SSH_DIR"

echo
