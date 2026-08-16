#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - SMTP Enumeration Module
# Usage:
#   ./smtp.sh <TARGET> <TARGET_DIRECTORY>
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

SMTP_DIR="$TARGET_DIR/08_smtp"
mkdir -p "$SMTP_DIR"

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
echo "                   SMTP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $SMTP_DIR"
echo

# ------------------------------------------------------------
# Detect available SMTP ports
# ------------------------------------------------------------

PORTS=(25 465 587)

for PORT in "${PORTS[@]}"; do

    if exists nc; then

        log "Checking SMTP port $PORT..."

        if nc -z -w 3 "$TARGET" "$PORT" >/dev/null 2>&1; then
            ok "TCP/$PORT is reachable"
            echo "$PORT" >> "$SMTP_DIR/open_ports.txt"
        fi

    fi

done

# ------------------------------------------------------------
# SMTP banner
# ------------------------------------------------------------

if exists nc; then

    log "Collecting SMTP banners..."

    : > "$SMTP_DIR/banners.txt"

    while read -r PORT; do

        [[ -z "$PORT" ]] && continue

        echo "============================================================" \
            >> "$SMTP_DIR/banners.txt"

        echo "PORT: $PORT" \
            >> "$SMTP_DIR/banners.txt"

        echo "============================================================" \
            >> "$SMTP_DIR/banners.txt"

        timeout 5 nc "$TARGET" "$PORT" \
            >> "$SMTP_DIR/banners.txt" 2>&1 || true

        echo \
            >> "$SMTP_DIR/banners.txt"

    done < "$SMTP_DIR/open_ports.txt" 2>/dev/null || true

    ok "SMTP banners saved."

else

    warn "nc is not installed - skipping banner collection."

fi

# ------------------------------------------------------------
# Nmap SMTP enumeration
# ------------------------------------------------------------

if exists nmap; then

    log "Running Nmap SMTP enumeration..."

    nmap \
        -Pn \
        -n \
        -p 25,465,587 \
        -sV \
        --script smtp-commands,smtp-open-relay \
        "$TARGET" \
        -oN "$SMTP_DIR/nmap_smtp.txt" \
        2>&1

    ok "Nmap SMTP results saved."

fi

# ------------------------------------------------------------
# Extract SMTP commands
# ------------------------------------------------------------

log "Extracting SMTP capabilities..."

{
    echo "============================================================"
    echo "SMTP CAPABILITIES"
    echo "============================================================"

    grep -Ei \
        'EHLO|HELO|STARTTLS|AUTH|PIPELINING|SIZE|8BITMIME|VRFY|EXPN|HELP' \
        "$SMTP_DIR/banners.txt" \
        "$SMTP_DIR/nmap_smtp.txt" \
        2>/dev/null || true

} > "$SMTP_DIR/capabilities.txt"

# ------------------------------------------------------------
# Check for relay indicators
# ------------------------------------------------------------

log "Checking collected output for relay indicators..."

{
    echo "============================================================"
    echo "SMTP RELAY INDICATORS"
    echo "============================================================"

    grep -Ei \
        'open relay|relay|smtp-open-relay|not permitted|denied' \
        "$SMTP_DIR/nmap_smtp.txt" \
        2>/dev/null || true

} > "$SMTP_DIR/relay_indicators.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$SMTP_DIR/SMTP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                    SMTP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Reachable SMTP ports:"
    if [[ -s "$SMTP_DIR/open_ports.txt" ]]; then
        sort -n -u "$SMTP_DIR/open_ports.txt"
    else
        echo "None detected by nc."
    fi

    echo
    echo "Potentially interesting findings:"

    grep -Ei \
        'open relay|STARTTLS|AUTH|VRFY|EXPN|version|banner' \
        "$SMTP_DIR/nmap_smtp.txt" \
        "$SMTP_DIR/banners.txt" \
        2>/dev/null | head -n 30 || true

    echo
    echo "Collected files:"
    find "$SMTP_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "SMTP enumeration completed."
ok "Results saved to: $SMTP_DIR"

echo