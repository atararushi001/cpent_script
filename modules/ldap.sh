#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - LDAP Enumeration Module
# Usage:
#   ./ldap.sh <TARGET> <TARGET_DIRECTORY>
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

LDAP_DIR="$TARGET_DIR/10_ldap"
mkdir -p "$LDAP_DIR"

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
echo "                   LDAP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $LDAP_DIR"
echo

# ------------------------------------------------------------
# LDAP RootDSE
# ------------------------------------------------------------

if exists ldapsearch; then

    log "Querying LDAP RootDSE..."

    ldapsearch \
        -x \
        -H "ldap://$TARGET" \
        -s base \
        -b "" \
        "(objectClass=*)" \
        namingContexts \
        defaultNamingContext \
        rootDomainNamingContext \
        dnsHostName \
        supportedLDAPVersion \
        supportedSASLMechanisms \
        > "$LDAP_DIR/rootdse.txt" 2>&1

    ok "RootDSE information saved."

else

    warn "ldapsearch is not installed."
    warn "On Kali it is normally provided by ldap-utils."

fi

# ------------------------------------------------------------
# Domain discovery
# ------------------------------------------------------------

if exists ldapsearch; then

    log "Collecting domain naming information..."

    ldapsearch \
        -x \
        -H "ldap://$TARGET" \
        -s base \
        -b "" \
        "(objectClass=*)" \
        namingContexts \
        defaultNamingContext \
        rootDomainNamingContext \
        > "$LDAP_DIR/domain_info.txt" 2>&1

    ok "Domain information saved."

fi

# ------------------------------------------------------------
# Nmap LDAP enumeration
# ------------------------------------------------------------

if exists nmap; then

    log "Running Nmap LDAP enumeration..."

    nmap \
        -Pn \
        -n \
        -p 389,636,3268,3269 \
        -sV \
        --script ldap-rootdse \
        "$TARGET" \
        -oN "$LDAP_DIR/nmap_ldap.txt" \
        2>&1

    ok "Nmap LDAP results saved."

fi

# ------------------------------------------------------------
# Check LDAP ports
# ------------------------------------------------------------

if exists nc; then

    log "Checking LDAP ports..."

    {
        for PORT in 389 636 3268 3269; do

            if nc -z -w 3 "$TARGET" "$PORT" >/dev/null 2>&1; then
                echo "[+] TCP/$PORT reachable"
            fi

        done
    } > "$LDAP_DIR/port_check.txt"

    cat "$LDAP_DIR/port_check.txt"

fi

# ------------------------------------------------------------
# Extract interesting LDAP information
# ------------------------------------------------------------

log "Extracting LDAP findings..."

{
    echo "============================================================"
    echo "LDAP ROOTDSE / DOMAIN FINDINGS"
    echo "============================================================"

    grep -Ei \
        'namingContexts|defaultNamingContext|rootDomainNamingContext|dnsHostName|supportedLDAPVersion|supportedSASLMechanisms' \
        "$LDAP_DIR/rootdse.txt" \
        "$LDAP_DIR/domain_info.txt" \
        "$LDAP_DIR/nmap_ldap.txt" \
        2>/dev/null || true

} > "$LDAP_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$LDAP_DIR/LDAP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                   LDAP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Potential naming contexts:"
    grep -Ei \
        'namingContexts:|defaultNamingContext:|rootDomainNamingContext:' \
        "$LDAP_DIR/rootdse.txt" \
        "$LDAP_DIR/domain_info.txt" \
        2>/dev/null || true

    echo
    echo "LDAP hostname information:"
    grep -Ei \
        'dnsHostName:' \
        "$LDAP_DIR/rootdse.txt" \
        2>/dev/null || true

    echo
    echo "Supported LDAP versions:"
    grep -Ei \
        'supportedLDAPVersion:' \
        "$LDAP_DIR/rootdse.txt" \
        2>/dev/null || true

    echo
    echo "Collected files:"
    find "$LDAP_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "LDAP enumeration completed."
ok "Results saved to: $LDAP_DIR"

echo