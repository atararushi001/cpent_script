#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - DNS / Subdomain Enumeration Module
#
# Usage:
#   ./enum_subdomains.sh <TARGET> <TARGET_DIRECTORY>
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

DNS_DIR="$TARGET_DIR/22_dns_subdomains"
mkdir -p "$DNS_DIR"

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
echo "               DNS / SUBDOMAIN ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $DNS_DIR"
echo

# ------------------------------------------------------------
# Basic DNS records
# ------------------------------------------------------------

if command -v dig >/dev/null 2>&1; then

    log "Collecting DNS records..."

    {
        echo "===== A ====="
        dig +short A "$TARGET"

        echo
        echo "===== AAAA ====="
        dig +short AAAA "$TARGET"

        echo
        echo "===== CNAME ====="
        dig +short CNAME "$TARGET"

        echo
        echo "===== MX ====="
        dig +short MX "$TARGET"

        echo
        echo "===== NS ====="
        dig +short NS "$TARGET"

        echo
        echo "===== TXT ====="
        dig +short TXT "$TARGET"

    } > "$DNS_DIR/dns_records.txt" 2>&1

    ok "DNS records saved."

else
    warn "dig is not installed."
fi

# ------------------------------------------------------------
# Subdomain wordlist
# ------------------------------------------------------------

WORDLIST=""

for candidate in \
    /usr/share/seclists/Discovery/DNS/subdomains-top1million-5000.txt \
    /usr/share/seclists/Discovery/DNS/bitquark-subdomains-top100000.txt \
    /usr/share/wordlists/dnsmap.txt
do
    if [[ -f "$candidate" ]]; then
        WORDLIST="$candidate"
        break
    fi
done

# ------------------------------------------------------------
# Controlled DNS brute-force enumeration
# ------------------------------------------------------------

if command -v dnsx >/dev/null 2>&1 && [[ -n "$WORDLIST" ]]; then

    log "Enumerating DNS names with dnsx..."

    sed "s/\./\\./g" "$WORDLIST" |
        awk -v d="$TARGET" '{print $0 "." d}' |
        dnsx \
            -silent \
            -a \
            -resp \
            > "$DNS_DIR/dnsx.txt" 2>&1 || true

    ok "dnsx results saved."

elif command -v gobuster >/dev/null 2>&1 && [[ -n "$WORDLIST" ]]; then

    log "Enumerating DNS names with gobuster..."

    gobuster dns \
        -d "$TARGET" \
        -w "$WORDLIST" \
        -t 20 \
        --timeout 5s \
        -o "$DNS_DIR/gobuster_dns.txt" \
        2>&1 || true

    ok "Gobuster DNS results saved."

elif command -v dnsrecon >/dev/null 2>&1; then

    log "Running dnsrecon..."

    dnsrecon \
        -d "$TARGET" \
        -a \
        > "$DNS_DIR/dnsrecon.txt" 2>&1 || true

    ok "dnsrecon results saved."

else

    warn "No suitable DNS enumeration tool/wordlist found."

fi

# ------------------------------------------------------------
# Zone transfer check
# ------------------------------------------------------------

if command -v dig >/dev/null 2>&1; then

    log "Checking authoritative nameservers for AXFR..."

    {
        for NS in $(dig +short NS "$TARGET"); do

            NS="${NS%.}"

            echo "============================================================"
            echo "Nameserver: $NS"
            echo "============================================================"

            dig \
                +noall \
                +answer \
                AXFR \
                "$TARGET" \
                "@$NS" \
                2>&1 || true

            echo

        done

    } > "$DNS_DIR/zone_transfer.txt"

    ok "Zone-transfer checks saved."

fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting DNS findings..."

{
    echo "============================================================"
    echo "DNS / SUBDOMAIN FINDINGS"
    echo "============================================================"

    cat "$DNS_DIR/dns_records.txt" 2>/dev/null || true

    echo

    if [[ -f "$DNS_DIR/gobuster_dns.txt" ]]; then
        cat "$DNS_DIR/gobuster_dns.txt"
    fi

    if [[ -f "$DNS_DIR/dnsx.txt" ]]; then
        cat "$DNS_DIR/dnsx.txt"
    fi

    if [[ -f "$DNS_DIR/dnsrecon.txt" ]]; then
        cat "$DNS_DIR/dnsrecon.txt"
    fi

    echo
    echo "===== AXFR ====="

    grep -Ei \
        'SOA|NS|A[[:space:]]|MX|Transfer failed|REFUSED|denied' \
        "$DNS_DIR/zone_transfer.txt" \
        2>/dev/null |
        head -n 150 || true

} > "$DNS_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$DNS_DIR/DNS_SUBDOMAIN_SUMMARY.txt"

{
    echo "============================================================"
    echo "            DNS / SUBDOMAIN ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Wordlist:"
    echo "${WORDLIST:-Not found}"

    echo
    echo "DNS records:"
    cat "$DNS_DIR/dns_records.txt" 2>/dev/null || true

    echo
    echo "Subdomain results:"
    for file in \
        "$DNS_DIR/dnsx.txt" \
        "$DNS_DIR/gobuster_dns.txt" \
        "$DNS_DIR/dnsrecon.txt"
    do
        if [[ -f "$file" ]]; then
            echo "----- $(basename "$file") -----"
            head -n 100 "$file"
        fi
    done

    echo
    echo "AXFR check:"
    if [[ -f "$DNS_DIR/zone_transfer.txt" ]]; then
        grep -Ei \
            'SOA|Transfer failed|REFUSED|denied' \
            "$DNS_DIR/zone_transfer.txt" \
            2>/dev/null |
            head -n 50 || true
    fi

    echo
    echo "Collected files:"
    find "$DNS_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "DNS/subdomain enumeration completed."
ok "Results saved to: $DNS_DIR"

echo