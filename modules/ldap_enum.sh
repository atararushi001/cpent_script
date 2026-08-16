#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - LDAP Enumeration Module
#
# Usage:
#   ./ldap_enum.sh <TARGET> <TARGET_DIRECTORY>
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

LDAP_DIR="$TARGET_DIR/28_ldap"
mkdir -p "$LDAP_DIR"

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
echo "                    LDAP ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $LDAP_DIR"
echo

# ------------------------------------------------------------
# LDAP / LDAPS service detection
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Checking LDAP ports..."

    nmap \
        -Pn \
        -n \
        -p 389,636,3268,3269 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$LDAP_DIR/service.txt" \
        2>&1

    ok "LDAP service information saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# LDAP root DSE - anonymous query
# ------------------------------------------------------------

if command -v ldapsearch >/dev/null 2>&1; then

    log "Querying LDAP Root DSE anonymously..."

    ldapsearch \
        -x \
        -H "ldap://$TARGET:389" \
        -s base \
        -b "" \
        "(objectClass=*)" \
        namingContexts \
        defaultNamingContext \
        rootDomainNamingContext \
        dnsHostName \
        supportedLDAPVersion \
        supportedSASLMechanisms \
        > "$LDAP_DIR/root_dse.txt" 2>&1 || true

    ok "LDAP Root DSE information saved."

else
    warn "ldapsearch is not installed."
fi

# ------------------------------------------------------------
# LDAPS certificate
# ------------------------------------------------------------

if command -v openssl >/dev/null 2>&1; then

    log "Checking LDAPS certificate..."

    timeout 10 openssl s_client \
        -connect "$TARGET:636" \
        -servername "$TARGET" \
        -showcerts \
        </dev/null \
        > "$LDAP_DIR/ldaps_certificate.txt" 2>&1 || true

    ok "LDAPS certificate information saved."

fi

# ------------------------------------------------------------
# Nmap LDAP scripts
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running Nmap LDAP enumeration..."

    nmap \
        -Pn \
        -n \
        -p 389,636,3268,3269 \
        --script ldap-rootdse \
        "$TARGET" \
        -oN "$LDAP_DIR/nmap_ldap.txt" \
        2>&1

    ok "Nmap LDAP results saved."

fi

# ------------------------------------------------------------
# Extract findings
# ------------------------------------------------------------

log "Extracting LDAP findings..."

{
    echo "============================================================"
    echo "LDAP FINDINGS"
    echo "============================================================"

    grep -RhiE \
        'defaultNamingContext|rootDomainNamingContext|namingContexts|dnsHostName|supportedLDAPVersion|supportedSASLMechanisms|domain|forest|LDAP|LDAPS' \
        "$LDAP_DIR"/*.txt \
        2>/dev/null |
        head -n 200 || true

} > "$LDAP_DIR/interesting_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$LDAP_DIR/LDAP_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  LDAP ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "LDAP services:"
    grep -E \
        '^(389|636|3268|3269)/tcp[[:space:]]+' \
        "$LDAP_DIR/service.txt" \
        2>/dev/null || true

    echo
    echo "Root DSE:"
    if [[ -f "$LDAP_DIR/root_dse.txt" ]]; then
        cat "$LDAP_DIR/root_dse.txt"
    else
        echo "No Root DSE result."
    fi

    echo
    echo "Domain/forest indicators:"
    grep -RhiE \
        'defaultNamingContext|rootDomainNamingContext|namingContexts|dnsHostName' \
        "$LDAP_DIR"/*.txt \
        2>/dev/null |
        head -n 80 || true

    echo
    echo "Collected files:"
    find "$LDAP_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "LDAP enumeration completed."
ok "Results saved to: $LDAP_DIR"

echo