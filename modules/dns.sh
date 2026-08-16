#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - DNS Enumeration Module
# Usage:
#   ./dns.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / CPENT exam environments only.
# Enumeration only.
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

DNS_DIR="$TARGET_DIR/06_dns"
mkdir -p "$DNS_DIR"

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
echo "                    DNS ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $DNS_DIR"
echo

# ------------------------------------------------------------
# Basic DNS records
# ------------------------------------------------------------

if exists dig; then

    log "Collecting DNS records..."

    {
        echo "============================================================"
        echo "A RECORD"
        echo "============================================================"
        dig "$TARGET" A

        echo
        echo "============================================================"
        echo "AAAA RECORD"
        echo "============================================================"
        dig "$TARGET" AAAA

        echo
        echo "============================================================"
        echo "NS RECORD"
        echo "============================================================"
        dig "$TARGET" NS

        echo
        echo "============================================================"
        echo "MX RECORD"
        echo "============================================================"
        dig "$TARGET" MX

        echo
        echo "============================================================"
        echo "TXT RECORD"
        echo "============================================================"
        dig "$TARGET" TXT

        echo
        echo "============================================================"
        echo "SOA RECORD"
        echo "============================================================"
        dig "$TARGET" SOA

        echo
        echo "============================================================"
        echo "CNAME RECORD"
        echo "============================================================"
        dig "$TARGET" CNAME

    } > "$DNS_DIR/dns_records.txt" 2>&1

    ok "DNS records saved."

else

    warn "dig is not installed."

fi

# ------------------------------------------------------------
# Short DNS output
# ------------------------------------------------------------

if exists dig; then

    log "Collecting concise DNS results..."

    {
        echo "A:"
        dig +short A "$TARGET"

        echo
        echo "AAAA:"
        dig +short AAAA "$TARGET"

        echo
        echo "NS:"
        dig +short NS "$TARGET"

        echo
        echo "MX:"
        dig +short MX "$TARGET"

        echo
        echo "TXT:"
        dig +short TXT "$TARGET"

    } > "$DNS_DIR/dns_short.txt"

fi

# ------------------------------------------------------------
# Reverse DNS
# ------------------------------------------------------------

if exists dig; then

    IP="$(
        dig +short A "$TARGET" |
        grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' |
        head -n 1
    )"

    if [[ -n "$IP" ]]; then

        log "Performing reverse DNS lookup for $IP..."

        dig -x "$IP" \
            > "$DNS_DIR/reverse_dns.txt" 2>&1

        ok "Reverse DNS results saved."

    else

        warn "No IPv4 address found for reverse DNS."

    fi

fi

# ------------------------------------------------------------
# DNS zone transfer check
# ------------------------------------------------------------

if exists dig; then

    log "Checking authoritative nameservers for zone transfer..."

    NS_LIST="$DNS_DIR/nameservers.txt"

    dig +short NS "$TARGET" > "$NS_LIST"

    : > "$DNS_DIR/zone_transfer.txt"

    while read -r NS; do

        [[ -z "$NS" ]] && continue

        echo "============================================================" \
            >> "$DNS_DIR/zone_transfer.txt"

        echo "Nameserver: $NS" \
            >> "$DNS_DIR/zone_transfer.txt"

        echo "============================================================" \
            >> "$DNS_DIR/zone_transfer.txt"

        dig @"$NS" "$TARGET" AXFR \
            >> "$DNS_DIR/zone_transfer.txt" 2>&1

        echo \
            >> "$DNS_DIR/zone_transfer.txt"

    done < "$NS_LIST"

    ok "Zone-transfer checks saved."

fi

# ------------------------------------------------------------
# Nmap DNS scripts
# ------------------------------------------------------------

if exists nmap; then

    log "Running Nmap DNS enumeration..."

    nmap \
        -Pn \
        -n \
        -p 53 \
        --script dns-recursion,dns-service-discovery \
        "$TARGET" \
        -oN "$DNS_DIR/nmap_dns.txt" \
        2>&1

    ok "Nmap DNS results saved."

fi

# ------------------------------------------------------------
# DNS summary
# ------------------------------------------------------------

SUMMARY="$DNS_DIR/DNS_SUMMARY.txt"

{
    echo "============================================================"
    echo "                    DNS ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Nameservers:"
    if [[ -f "$DNS_DIR/nameservers.txt" ]]; then
        cat "$DNS_DIR/nameservers.txt"
    else
        echo "No nameservers collected."
    fi

    echo
    echo "IPv4 addresses:"
    if exists dig; then
        dig +short A "$TARGET"
    fi

    echo
    echo "Potential zone-transfer result:"
    if [[ -f "$DNS_DIR/zone_transfer.txt" ]]; then
        grep -Ei 'ANSWER|AXFR|SOA|REFUSED|NOTAUTH|TRANSFER' \
            "$DNS_DIR/zone_transfer.txt" || true
    fi

    echo
    echo "Collected files:"
    find "$DNS_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "DNS enumeration completed."
ok "Results saved to: $DNS_DIR"

echo