#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Host / OS Enumeration Module
#
# Usage:
#   ./host_info.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

HOST_DIR="$TARGET_DIR/39_host_info"
mkdir -p "$HOST_DIR"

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
echo "                  HOST / OS ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $HOST_DIR"
echo

# ------------------------------------------------------------
# OS / service fingerprinting
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running OS and service fingerprinting..."

    nmap \
        -Pn \
        -n \
        -O \
        --osscan-guess \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$HOST_DIR/os_fingerprint.txt" \
        2>&1 || true

    ok "OS fingerprint saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# Hostname / DNS information
# ------------------------------------------------------------

log "Collecting hostname information..."

{
    echo "===== getent hosts ====="
    if command -v getent >/dev/null 2>&1; then
        getent hosts "$TARGET" 2>&1 || true
    fi

    echo
    echo "===== Reverse DNS ====="
    if command -v dig >/dev/null 2>&1; then
        dig +short -x "$TARGET" 2>&1 || true
    fi

    echo
    echo "===== nslookup ====="
    if command -v nslookup >/dev/null 2>&1; then
        nslookup "$TARGET" 2>&1 || true
    fi

} > "$HOST_DIR/hostname_dns.txt"

ok "Hostname/DNS information saved."

# ------------------------------------------------------------
# TTL / basic network fingerprint
# ------------------------------------------------------------

if command -v ping >/dev/null 2>&1; then

    log "Collecting basic network response information..."

    ping \
        -c 3 \
        -W 2 \
        "$TARGET" \
        > "$HOST_DIR/ping.txt" 2>&1 || true

    ok "Ping information saved."

fi

# ------------------------------------------------------------
# Nmap host scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting general host information..."

    nmap \
        -Pn \
        -n \
        -sV \
        --script banner \
        "$TARGET" \
        -oN "$HOST_DIR/banner_services.txt" \
        2>&1 || true

    ok "Service banner information saved."

fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting host findings..."

{
    echo "============================================================"
    echo "HOST / OS FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'OS details|Running:|OS CPE|Device type|Aggressive OS guesses|Service Info|hostname|domain|workgroup|TTL=|reverse|PTR' \
        "$HOST_DIR"/*.txt \
        2>/dev/null |
        head -n 250 || true

} > "$HOST_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$HOST_DIR/HOST_INFO_SUMMARY.txt"

{
    echo "============================================================"
    echo "                HOST / OS ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "OS indicators:"
    grep -Ei \
        'OS details|Running:|OS CPE|Device type|Aggressive OS guesses' \
        "$HOST_DIR/os_fingerprint.txt" \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Hostname/DNS:"
    cat "$HOST_DIR/hostname_dns.txt" 2>/dev/null || true

    echo
    echo "Network response:"
    grep -Ei \
        'bytes from|ttl=|packet loss|rtt|round-trip' \
        "$HOST_DIR/ping.txt" \
        2>/dev/null || true

    echo
    echo "Collected files:"
    find "$HOST_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Host/OS enumeration completed."
ok "Results saved to: $HOST_DIR"

echo