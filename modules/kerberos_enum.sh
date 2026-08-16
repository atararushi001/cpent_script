#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Kerberos Enumeration Module
#
# Usage:
#   ./kerberos_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Enumeration only - no credential attacks.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

KERB_DIR="$TARGET_DIR/29_kerberos"
mkdir -p "$KERB_DIR"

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
echo "                  KERBEROS ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $KERB_DIR"
echo

# ------------------------------------------------------------
# Kerberos service detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking Kerberos ports..."

    nmap \
        -Pn \
        -n \
        -p 88,464 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$KERB_DIR/service.txt" \
        2>&1

    ok "Kerberos service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# Nmap Kerberos information
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Collecting Kerberos service information..."

    nmap \
        -Pn \
        -n \
        -p 88,464 \
        --script krb5-enum-users \
        "$TARGET" \
        -oN "$KERB_DIR/nmap_kerberos.txt" \
        2>&1 || true

    ok "Kerberos Nmap results saved."

fi

# ------------------------------------------------------------
# DNS SRV records for Kerberos
# ------------------------------------------------------------

if command -v dig >/dev/null 2>&1; then

    log "Checking Kerberos-related DNS records..."

    {
        echo "===== _kerberos._tcp ====="
        dig +short SRV _kerberos._tcp."$TARGET"

        echo
        echo "===== _kerberos._udp ====="
        dig +short SRV _kerberos._udp."$TARGET"

        echo
        echo "===== _kerberos-master._tcp ====="
        dig +short SRV _kerberos-master._tcp."$TARGET"

        echo
        echo "===== _kpasswd._tcp ====="
        dig +short SRV _kpasswd._tcp."$TARGET"

        echo
        echo "===== _ldap._tcp ====="
        dig +short SRV _ldap._tcp."$TARGET"

    } > "$KERB_DIR/dns_srv.txt" 2>&1

    ok "Kerberos/AD DNS records saved."

else
    warn "dig is not installed."
fi

# ------------------------------------------------------------
# NTP/time information
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking NTP service availability..."

    nmap \
        -Pn \
        -n \
        -sU \
        -p 123 \
        -sV \
        "$TARGET" \
        -oN "$KERB_DIR/ntp_check.txt" \
        2>&1 || true

fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting Kerberos findings..."

{
    echo "============================================================"
    echo "KERBEROS FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'Kerberos|krb5|KDC|kpasswd|realm|domain|88/tcp|464/tcp|_kerberos|_ldap|_kpasswd|principal' \
        "$KERB_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$KERB_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$KERB_DIR/KERBEROS_SUMMARY.txt"

{
    echo "============================================================"
    echo "               KERBEROS ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Kerberos services:"
    grep -E \
        '^(88|464)/tcp[[:space:]]+' \
        "$KERB_DIR/service.txt" \
        2>/dev/null || true

    echo
    echo "Kerberos/AD DNS SRV records:"
    cat "$KERB_DIR/dns_srv.txt" 2>/dev/null || true

    echo
    echo "Potential domain/KDC indicators:"
    grep -RhiE \
        'KDC|realm|domain|_kerberos|_ldap|_kpasswd' \
        "$KERB_DIR"/*.txt \
        2>/dev/null |
        head -n 100 || true

    echo
    echo "Collected files:"
    find "$KERB_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Kerberos enumeration completed."
ok "Results saved to: $KERB_DIR"

echo