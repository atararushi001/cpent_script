#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - DNS Enumeration Module
#
# Usage:
#   ./dns_enum.sh <TARGET> <TARGET_DIRECTORY>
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

DNS_DIR="$TARGET_DIR/35_dns"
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
echo "                     DNS ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $DNS_DIR"
echo

if ! command -v dig >/dev/null 2>&1; then
    warn "dig is not installed."
    exit 1
fi

# ------------------------------------------------------------
# Standard DNS records
# ------------------------------------------------------------

log "Collecting standard DNS records..."

{
    for TYPE in A AAAA CNAME MX NS TXT SOA CAA; do
        echo "============================================================"
        echo "$TYPE"
        echo "============================================================"
        dig +noall +answer "$TARGET" "$TYPE" 2>&1 || true
        echo
    done
} > "$DNS_DIR/records.txt"

ok "DNS records saved."

# ------------------------------------------------------------
# Reverse DNS
# ------------------------------------------------------------

log "Checking reverse DNS..."

{
    for IP in $(dig +short A "$TARGET"); do
        echo "===== $IP ====="
        dig +noall +answer -x "$IP" 2>&1 || true
        echo
    done
} > "$DNS_DIR/reverse_dns.txt"

ok "Reverse DNS results saved."

# ------------------------------------------------------------
# DNS server information
# ------------------------------------------------------------

log "Checking authoritative DNS servers..."

dig +short NS "$TARGET" > "$DNS_DIR/nameservers.txt" 2>&1 || true

# ------------------------------------------------------------
# Zone transfer check
# ------------------------------------------------------------

log "Checking authoritative nameservers for AXFR..."

{
    while IFS= read -r NS; do
        [[ -z "$NS" ]] && continue
        NS="${NS%.}"

        echo "============================================================"
        echo "Nameserver: $NS"
        echo "============================================================"

        dig +noall +answer AXFR "$TARGET" "@$NS" 2>&1 || true
        echo
    done < "$DNS_DIR/nameservers.txt"
} > "$DNS_DIR/zone_transfer.txt"

ok "AXFR checks saved."

# ------------------------------------------------------------
# Common DNS service records
# ------------------------------------------------------------

log "Checking common service-discovery records..."

{
    for RECORD in \
        "_ldap._tcp.$TARGET" \
        "_kerberos._tcp.$TARGET" \
        "_kerberos._udp.$TARGET" \
        "_kpasswd._tcp.$TARGET" \
        "_sip._tcp.$TARGET" \
        "_xmpp-client._tcp.$TARGET" \
        "_minecraft._tcp.$TARGET"

    do
        echo "============================================================"
        echo "$RECORD"
        echo "============================================================"

        dig +short SRV "$RECORD" 2>&1 || true
        echo
    done
} > "$DNS_DIR/service_records.txt"

ok "DNS service records saved."

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting DNS findings..."

{
    echo "============================================================"
    echo "DNS FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'A[[:space:]]|AAAA|CNAME|MX|NS|TXT|SOA|CAA|SRV|AXFR|Transfer failed|REFUSED|SERVFAIL|NXDOMAIN' \
        "$DNS_DIR"/*.txt \
        2>/dev/null |
        head -n 250 || true

} > "$DNS_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$DNS_DIR/DNS_SUMMARY.txt"

{
    echo "============================================================"
    echo "                    DNS ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "A records:"
    dig +short A "$TARGET" 2>/dev/null || true

    echo
    echo "AAAA records:"
    dig +short AAAA "$TARGET" 2>/dev/null || true

    echo
    echo "MX records:"
    dig +short MX "$TARGET" 2>/dev/null || true

    echo
    echo "NS records:"
    cat "$DNS_DIR/nameservers.txt" 2>/dev/null || true

    echo
    echo "TXT records:"
    dig +short TXT "$TARGET" 2>/dev/null || true

    echo
    echo "Service-discovery records:"
    grep -v '^=' "$DNS_DIR/service_records.txt" 2>/dev/null |
        sed '/^[[:space:]]*$/d' |
        head -n 100 || true

    echo
    echo "AXFR indicators:"
    grep -Ei \
        'Transfer failed|REFUSED|SERVFAIL|SOA|[[:space:]]IN[[:space:]]' \
        "$DNS_DIR/zone_transfer.txt" \
        2>/dev/null |
        head -n 80 || true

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

ok "DNS enumeration completed."
ok "Results saved to: $DNS_DIR"

echo