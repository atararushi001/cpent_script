#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - FTP Enumeration Module
#
# Usage:
#   ./ftp_enum.sh <TARGET> <TARGET_DIRECTORY>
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

FTP_DIR="$TARGET_DIR/26_ftp"
mkdir -p "$FTP_DIR"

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
echo "                     FTP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $FTP_DIR"
echo

# ------------------------------------------------------------
# FTP service/version
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Enumerating FTP service..."

    nmap \
        -Pn \
        -n \
        -p 21 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$FTP_DIR/service.txt" \
        2>&1

    ok "FTP service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# FTP Nmap scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking FTP configuration..."

    nmap \
        -Pn \
        -n \
        -p 21 \
        --script ftp-anon,ftp-syst,ftp-features \
        "$TARGET" \
        -oN "$FTP_DIR/nmap_ftp.txt" \
        2>&1

    ok "FTP configuration information saved."

fi

# ------------------------------------------------------------
# FTP banner
# ------------------------------------------------------------

if command -v nc >/dev/null 2>&1; then

    log "Collecting FTP banner..."

    timeout 5 nc "$TARGET" 21 \
        > "$FTP_DIR/banner.txt" 2>&1 || true

    ok "FTP banner saved."

elif command -v ncat >/dev/null 2>&1; then

    log "Collecting FTP banner..."

    timeout 5 ncat "$TARGET" 21 \
        > "$FTP_DIR/banner.txt" 2>&1 || true

    ok "FTP banner saved."

else
    warn "nc/ncat is not installed."
fi

# ------------------------------------------------------------
# Explicit anonymous login check
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Checking whether anonymous FTP access is accepted..."

    curl \
        --ftp-pasv \
        --max-time 8 \
        -u 'anonymous:anonymous@example.com' \
        "ftp://$TARGET/" \
        > "$FTP_DIR/anonymous_listing.txt" 2>&1 || true

    ok "Anonymous FTP check saved."

else
    warn "curl is not installed - skipping anonymous FTP check."
fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting FTP findings..."

{
    echo "============================================================"
    echo "FTP FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'vsftpd|ProFTPD|Pure-FTPd|FileZilla|FTP|230 |331 |530 |anonymous|AUTH|TLS|STARTTLS|FEAT|SYST' \
        "$FTP_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$FTP_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$FTP_DIR/FTP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  FTP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "FTP service:"
    grep -E \
        '^21/tcp[[:space:]]+' \
        "$FTP_DIR/service.txt" \
        2>/dev/null || true

    echo
    echo "Anonymous access indicators:"
    grep -Ei \
        '230 |anonymous|login successful|530 |permission denied' \
        "$FTP_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "FTP features:"
    grep -Ei \
        'AUTH|TLS|STARTTLS|FEAT|SYST|PASV|EPSV' \
        "$FTP_DIR/nmap_ftp.txt" \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Collected files:"
    find "$FTP_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "FTP enumeration completed."
ok "Results saved to: $FTP_DIR"

echo
