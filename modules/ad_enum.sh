#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Active Directory Enumeration
#
# Usage:
#   ./ad_enum.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / CPENT exam environments only.
# Enumeration only - no password spraying or exploitation.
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

AD_DIR="$TARGET_DIR/11_ad"
mkdir -p "$AD_DIR"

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
echo "             ACTIVE DIRECTORY ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $AD_DIR"
echo

# ------------------------------------------------------------
# Extract domain information from LDAP results
# ------------------------------------------------------------

DOMAIN=""

if [[ -f "$TARGET_DIR/10_ldap/rootdse.txt" ]]; then

    DOMAIN="$(
        grep -iE '^defaultNamingContext:' \
        "$TARGET_DIR/10_ldap/rootdse.txt" |
        head -n 1 |
        cut -d ':' -f 2- |
        sed 's/^[[:space:]]*//'
    )"

fi

if [[ -z "$DOMAIN" && -f "$TARGET_DIR/10_ldap/domain_info.txt" ]]; then

    DOMAIN="$(
        grep -iE '^defaultNamingContext:' \
        "$TARGET_DIR/10_ldap/domain_info.txt" |
        head -n 1 |
        cut -d ':' -f 2- |
        sed 's/^[[:space:]]*//'
    )"

fi

echo "Detected naming context: ${DOMAIN:-Not detected}"
echo

# ------------------------------------------------------------
# Nmap AD-related enumeration
# ------------------------------------------------------------

if exists nmap; then

    log "Running Kerberos/LDAP/SMB service enumeration..."

    nmap \
        -Pn \
        -n \
        -p 53,88,135,139,389,445,464,636,3268,3269 \
        -sV \
        --script smb-os-discovery,smb2-security-mode,ldap-rootdse \
        "$TARGET" \
        -oN "$AD_DIR/nmap_ad.txt" \
        2>&1

    ok "Nmap AD results saved."

fi

# ------------------------------------------------------------
# Kerberos service check
# ------------------------------------------------------------

if exists nc; then

    log "Checking Kerberos ports..."

    {
        for PORT in 88 464; do
            if nc -z -w 3 "$TARGET" "$PORT" >/dev/null 2>&1; then
                echo "[+] TCP/$PORT reachable"
            else
                echo "[-] TCP/$PORT not reachable"
            fi
        done
    } > "$AD_DIR/kerberos_ports.txt"

    cat "$AD_DIR/kerberos_ports.txt"

fi

# ------------------------------------------------------------
# SMB domain information
# ------------------------------------------------------------

if exists smbclient; then

    log "Collecting SMB/domain information..."

    smbclient \
        -L "//$TARGET" \
        -N \
        > "$AD_DIR/smb_domain_info.txt" 2>&1

    ok "SMB domain information saved."

fi

# ------------------------------------------------------------
# RPC domain information
# ------------------------------------------------------------

if exists rpcclient; then

    log "Collecting anonymous RPC domain information..."

    rpcclient \
        -U "" \
        -N \
        "$TARGET" \
        -c "srvinfo;enumdomains;querydominfo" \
        > "$AD_DIR/rpc_domain_info.txt" 2>&1

    ok "RPC domain information saved."

fi

# ------------------------------------------------------------
# LDAP RootDSE copy/reference
# ------------------------------------------------------------

if [[ -f "$TARGET_DIR/10_ldap/rootdse.txt" ]]; then

    log "Copying LDAP RootDSE findings..."

    cp "$TARGET_DIR/10_ldap/rootdse.txt" \
       "$AD_DIR/rootdse.txt"

fi

# ------------------------------------------------------------
# Domain Controller indicators
# ------------------------------------------------------------

log "Extracting domain-controller indicators..."

{
    echo "============================================================"
    echo "DOMAIN / CONTROLLER INDICATORS"
    echo "============================================================"

    grep -Ei \
        'domain|workgroup|domain controller|dc|ldap|kerberos|dnsHostName|namingContexts|defaultNamingContext' \
        "$AD_DIR/nmap_ad.txt" \
        "$AD_DIR/smb_domain_info.txt" \
        "$AD_DIR/rpc_domain_info.txt" \
        "$AD_DIR/rootdse.txt" \
        2>/dev/null || true

} > "$AD_DIR/domain_indicators.txt"

# ------------------------------------------------------------
# Kerberos indicators
# ------------------------------------------------------------

log "Extracting Kerberos information..."

{
    echo "============================================================"
    echo "KERBEROS"
    echo "============================================================"

    grep -Ei \
        '88/tcp|464/tcp|kerberos|krb5' \
        "$AD_DIR/nmap_ad.txt" \
        "$AD_DIR/kerberos_ports.txt" \
        2>/dev/null || true

} > "$AD_DIR/kerberos_info.txt"

# ------------------------------------------------------------
# Optional ldapsearch authenticated/anonymous RootDSE
# ------------------------------------------------------------

if exists ldapsearch; then

    log "Performing additional RootDSE query..."

    ldapsearch \
        -x \
        -H "ldap://$TARGET" \
        -s base \
        -b "" \
        "(objectClass=*)" \
        "*" "+" \
        > "$AD_DIR/rootdse_full.txt" 2>&1

    ok "Full RootDSE response saved."

fi

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$AD_DIR/AD_SUMMARY.txt"

{
    echo "============================================================"
    echo "             ACTIVE DIRECTORY SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Naming Context:"
    if [[ -n "$DOMAIN" ]]; then
        echo "$DOMAIN"
    else
        echo "Not detected."
    fi

    echo
    echo "Kerberos:"
    if grep -q '\[+\]' "$AD_DIR/kerberos_ports.txt" 2>/dev/null; then
        cat "$AD_DIR/kerberos_ports.txt"
    else
        echo "No Kerberos ports confirmed."
    fi

    echo
    echo "Domain indicators:"
    grep -Ei \
        'domain|workgroup|domain controller|dnsHostName|namingContexts|defaultNamingContext' \
        "$AD_DIR/domain_indicators.txt" \
        2>/dev/null | head -n 50 || true

    echo
    echo "Collected files:"
    find "$AD_DIR" -maxdepth 1 -type f \
        -printf '%f\n' 2>/dev/null | sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Active Directory enumeration completed."
ok "Results saved to: $AD_DIR"

echo