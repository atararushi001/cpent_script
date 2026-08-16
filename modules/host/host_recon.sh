#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Host Reconnaissance
#
# Usage:
#   ./host_recon.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no exploitation or credential attacks.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

RECON_DIR="$TARGET_DIR/host/01_recon"
mkdir -p "$RECON_DIR"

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
echo "                 HOST RECONNAISSANCE"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $RECON_DIR"
echo

# ------------------------------------------------------------
# Basic reachability / DNS
# ------------------------------------------------------------

log "Collecting DNS and reachability information..."

if command -v getent >/dev/null 2>&1; then
    getent hosts "$TARGET" > "$RECON_DIR/dns_hosts.txt" 2>/dev/null || true
fi

if command -v dig >/dev/null 2>&1; then
    {
        echo "A:"
        dig +short A "$TARGET" 2>/dev/null
        echo
        echo "AAAA:"
        dig +short AAAA "$TARGET" 2>/dev/null
        echo
        echo "CNAME:"
        dig +short CNAME "$TARGET" 2>/dev/null
        echo
        echo "MX:"
        dig +short MX "$TARGET" 2>/dev/null
        echo
        echo "TXT:"
        dig +short TXT "$TARGET" 2>/dev/null
    } > "$RECON_DIR/dns_records.txt"
fi

if command -v ping >/dev/null 2>&1; then
    ping -c 2 -W 2 "$TARGET" > "$RECON_DIR/ping.txt" 2>&1 || true
fi

# ------------------------------------------------------------
# Port/service discovery
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running initial TCP service discovery..."

    nmap \
        -Pn \
        -n \
        -sV \
        --open \
        --reason \
        -T3 \
        "$TARGET" \
        -oN "$RECON_DIR/nmap_services.txt" \
        2>&1 || true

    ok "Nmap service discovery saved."

else
    warn "nmap is not installed; skipping service discovery."
fi

# ------------------------------------------------------------
# UDP top ports
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running limited UDP top-port discovery..."

    sudo -n true >/dev/null 2>&1
    if [[ $? -eq 0 ]]; then
        nmap \
            -Pn \
            -n \
            -sU \
            --top-ports 50 \
            --open \
            -T2 \
            "$TARGET" \
            -oN "$RECON_DIR/nmap_udp.txt" \
            2>&1 || true
    else
        warn "Passwordless sudo unavailable; skipping UDP scan."
    fi
fi

# ------------------------------------------------------------
# Service summary
# ------------------------------------------------------------

log "Creating service inventory..."

{
    echo "============================================================"
    echo "SERVICE INVENTORY"
    echo "============================================================"

    if [[ -f "$RECON_DIR/nmap_services.txt" ]]; then
        grep -E \
            '^[0-9]+/(tcp|udp)[[:space:]]+open' \
            "$RECON_DIR/nmap_services.txt" |
            head -n 500 || true
    fi

    echo
    echo "Potentially interesting services:"
    grep -Ei \
        'ssh|ftp|smtp|dns|http|https|smb|microsoft-ds|netbios|ldap|kerberos|rdp|winrm|mysql|mariadb|postgres|mongodb|redis|nfs|rpc|snmp|telnet|vnc|docker|jenkins|git' \
        "$RECON_DIR/nmap_services.txt" \
        2>/dev/null |
        head -n 500 || true

} > "$RECON_DIR/service_inventory.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$RECON_DIR/HOST_RECON_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  HOST RECON SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "DNS:"
    cat "$RECON_DIR/dns_hosts.txt" "$RECON_DIR/dns_records.txt" 2>/dev/null || true
    echo
    echo "Services:"
    cat "$RECON_DIR/service_inventory.txt" 2>/dev/null || true
    echo
    echo "IMPORTANT:"
    echo "This module performs reconnaissance only. Confirm service"
    echo "versions and exposure manually before further testing."
    echo
    echo "Collected files:"
    find "$RECON_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort
    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Host reconnaissance completed."
ok "Results saved to: $RECON_DIR"

echo