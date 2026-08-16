#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - FTP Enumeration Module
# Usage:
#   ./ftp.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / CPENT exam environments only.
# Enumeration only - no password brute forcing.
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

FTP_DIR="$TARGET_DIR/07_ftp"
mkdir -p "$FTP_DIR"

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
echo "                    FTP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $FTP_DIR"
echo

# ------------------------------------------------------------
# FTP banner / connection information
# ------------------------------------------------------------

if exists curl; then

    log "Collecting FTP banner and server information..."

    curl \
        -v \
        --max-time 10 \
        "ftp://$TARGET/" \
        > "$FTP_DIR/ftp_connection.txt" 2>&1

    ok "FTP connection information saved."

else

    warn "curl is not installed."

fi

# ------------------------------------------------------------
# Anonymous FTP check
# ------------------------------------------------------------

if exists curl; then

    log "Checking anonymous FTP access..."

    curl \
        --ftp-pasv \
        --user "anonymous:anonymous@example.com" \
        --max-time 15 \
        "ftp://$TARGET/" \
        > "$FTP_DIR/anonymous_listing.txt" 2>&1

    if grep -qiE '226|150|drwx|^-|<DIR>' \
        "$FTP_DIR/anonymous_listing.txt"; then

        ok "Possible anonymous FTP access detected."

    else

        warn "Anonymous FTP access was not confirmed."

    fi

fi

# ------------------------------------------------------------
# Nmap FTP scripts
# ------------------------------------------------------------

if exists nmap; then

    log "Running Nmap FTP enumeration..."

    nmap \
        -Pn \
        -n \
        -p 21 \
        -sV \
        --script ftp-anon,ftp-syst \
        "$TARGET" \
        -oN "$FTP_DIR/nmap_ftp.txt" \
        2>&1

    ok "Nmap FTP results saved."

fi

# ------------------------------------------------------------
# Search for useful FTP information
# ------------------------------------------------------------

log "Extracting interesting FTP findings..."

{
    echo "============================================================"
    echo "INTERESTING FTP FINDINGS"
    echo "============================================================"

    if [[ -f "$FTP_DIR/nmap_ftp.txt" ]]; then
        grep -Ei \
            'anonymous|ftp-syst|write|login|230|530|331|banner|version' \
            "$FTP_DIR/nmap_ftp.txt" || true
    fi

    echo
    echo "Anonymous listing indicators:"

    if [[ -f "$FTP_DIR/anonymous_listing.txt" ]]; then
        grep -Ei \
            '226|150|drwx|^-|<DIR>|failed|denied|530' \
            "$FTP_DIR/anonymous_listing.txt" || true
    fi

} > "$FTP_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$FTP_DIR/FTP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                    FTP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Important checks:"
    echo

    if grep -qiE 'anonymous.*(allowed|login|successful)|Anonymous FTP login allowed' \
        "$FTP_DIR/nmap_ftp.txt" 2>/dev/null; then
        echo "[!] Anonymous FTP may be enabled."
    else
        echo "[+] Anonymous FTP was not confirmed by Nmap."
    fi

    echo
    echo "Collected files:"
    find "$FTP_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "FTP enumeration completed."
ok "Results saved to: $FTP_DIR"

echo