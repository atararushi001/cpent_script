#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - UDP Enumeration Module
#
# Usage:
#   ./udp_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

UDP_DIR="$TARGET_DIR/12_udp"
mkdir -p "$UDP_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log() {
    echo -e "${BLUE}[*]${NC} $1"
}

ok() {
    echo -e "${GREEN}[+]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[!]${NC} $1"
}

echo -e "${CYAN}"
echo "============================================================"
echo "                    UDP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $UDP_DIR"
echo

# ------------------------------------------------------------
# Check Nmap
# ------------------------------------------------------------

if ! command -v nmap >/dev/null 2>&1; then
    warn "Nmap is not installed."
    exit 1
fi

# ------------------------------------------------------------
# Top UDP ports
# ------------------------------------------------------------

log "Scanning common UDP ports..."

nmap \
    -Pn \
    -n \
    -sU \
    --top-ports 100 \
    --reason \
    "$TARGET" \
    -oN "$UDP_DIR/udp_top100.txt" \
    2>&1

ok "Top UDP 100 scan completed."

# ------------------------------------------------------------
# Extract open/open-filtered ports
# ------------------------------------------------------------

awk '
/^[0-9]+\/udp[[:space:]]+(open|open\|filtered)/ {
    print $1
}
' "$UDP_DIR/udp_top100.txt" |
    sort -n -u > "$UDP_DIR/interesting_udp_ports.txt"

# ------------------------------------------------------------
# Service detection on discovered UDP ports
# ------------------------------------------------------------

if [[ -s "$UDP_DIR/interesting_udp_ports.txt" ]]; then

    UDP_PORTS="$(
        cut -d/ -f1 "$UDP_DIR/interesting_udp_ports.txt" |
        paste -sd, -
    )"

    log "UDP ports requiring further enumeration: $UDP_PORTS"

    nmap \
        -Pn \
        -n \
        -sU \
        -sV \
        -p "$UDP_PORTS" \
        --reason \
        "$TARGET" \
        -oN "$UDP_DIR/udp_services.txt" \
        2>&1

    ok "UDP service detection completed."

else

    warn "No interesting UDP ports identified in top-100 scan."

fi

# ------------------------------------------------------------
# Targeted UDP service checks
# ------------------------------------------------------------

if grep -qE '^53/udp[[:space:]]+open' "$UDP_DIR/udp_top100.txt" 2>/dev/null; then

    log "DNS over UDP detected."

    nmap \
        -Pn \
        -n \
        -sU \
        -p 53 \
        --script dns-recursion,dns-service-discovery \
        "$TARGET" \
        -oN "$UDP_DIR/dns_udp.txt" \
        2>&1
fi

if grep -qE '^161/udp[[:space:]]+open' "$UDP_DIR/udp_top100.txt" 2>/dev/null; then

    log "SNMP detected — running deep SNMP enumeration..."

    nmap \
        -Pn \
        -n \
        -sU \
        -p 161 \
        -sV \
        --script "snmp-info,snmp-interfaces,snmp-sysdescr,snmp-processes,snmp-win32-users,snmp-brute" \
        "$TARGET" \
        -oN "$UDP_DIR/snmp.txt" \
        2>&1

    if command -v snmpwalk >/dev/null 2>&1; then
        for comm in public private manager cisco; do
            log "Testing snmpwalk with community string: $comm..."
            snmpwalk -v2c -c "$comm" "$TARGET" 1.3.6.1.2.1.1 2>/dev/null >> "$UDP_DIR/snmpwalk_${comm}.txt" || true
        done
    fi
fi

if grep -qE '^123/udp[[:space:]]+open' "$UDP_DIR/udp_top100.txt" 2>/dev/null; then

    log "NTP detected."

    nmap \
        -Pn \
        -n \
        -sU \
        -p 123 \
        -sV \
        "$TARGET" \
        -oN "$UDP_DIR/ntp.txt" \
        2>&1
fi

if grep -qE '^69/udp[[:space:]]+open' "$UDP_DIR/udp_top100.txt" 2>/dev/null; then

    log "TFTP detected."

    nmap \
        -Pn \
        -n \
        -sU \
        -p 69 \
        -sV \
        "$TARGET" \
        -oN "$UDP_DIR/tftp.txt" \
        2>&1
fi

if grep -qE '^111/udp[[:space:]]+open' "$UDP_DIR/udp_top100.txt" 2>/dev/null; then

    log "RPC over UDP detected."

    nmap \
        -Pn \
        -n \
        -sU \
        -p 111 \
        -sV \
        --script rpcinfo \
        "$TARGET" \
        -oN "$UDP_DIR/rpc_udp.txt" \
        2>&1
fi

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$UDP_DIR/UDP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                    UDP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Interesting UDP ports:"
    if [[ -s "$UDP_DIR/interesting_udp_ports.txt" ]]; then
        cat "$UDP_DIR/interesting_udp_ports.txt"
    else
        echo "None identified."
    fi

    echo
    echo "Detected UDP services:"
    if [[ -f "$UDP_DIR/udp_services.txt" ]]; then
        grep -E \
            '^[0-9]+/udp[[:space:]]+(open|open\|filtered)' \
            "$UDP_DIR/udp_services.txt" \
            2>/dev/null || true
    else
        echo "No service scan performed."
    fi

    echo
    echo "Special service checks:"
    for file in dns_udp.txt snmp.txt ntp.txt tftp.txt rpc_udp.txt; do
        if [[ -f "$UDP_DIR/$file" ]]; then
            echo "[+] $file"
        fi
    done

    echo
    echo "Collected files:"
    find "$UDP_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "UDP enumeration completed."
ok "Results saved to: $UDP_DIR"

echo