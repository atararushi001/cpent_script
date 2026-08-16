#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Active Directory Reconnaissance
#
# Usage:
#   ./ad_recon.sh <DOMAIN> <TARGET_DIRECTORY> [DC_IP]
#
# Example:
#   ./ad_recon.sh corp.local output/10.10.10.25 10.10.10.10
#
# Authorized AD assessment environments only.
# Read-only reconnaissance; no password attacks or exploitation.
# ============================================================

set -u
set -o pipefail

DOMAIN="${1:-}"
TARGET_DIR="${2:-}"
DC_IP="${3:-}"

if [[ -z "$DOMAIN" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <DOMAIN> <TARGET_DIRECTORY> [DC_IP]"
    exit 1
fi

OUT="$TARGET_DIR/ad/01_recon"
mkdir -p "$OUT"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "              ACTIVE DIRECTORY RECONNAISSANCE"
echo "============================================================"
echo -e "${NC}"
echo "Domain : $DOMAIN"
echo "DC IP  : ${DC_IP:-not supplied}"
echo "Output : $OUT"
echo

# ------------------------------------------------------------
# DNS / domain discovery
# ------------------------------------------------------------

log "Collecting AD DNS records..."

if command -v dig >/dev/null 2>&1; then
    {
        echo "=== DOMAIN A ==="
        dig +short A "$DOMAIN" 2>/dev/null
        echo
        echo "=== LDAP SRV ==="
        dig +short SRV "_ldap._tcp.dc._msdcs.$DOMAIN" 2>/dev/null
        echo
        echo "=== KERBEROS SRV ==="
        dig +short SRV "_kerberos._tcp.$DOMAIN" 2>/dev/null
        echo
        echo "=== KERBEROS UDP ==="
        dig +short SRV "_kerberos._udp.$DOMAIN" 2>/dev/null
        echo
        echo "=== GC SRV ==="
        dig +short SRV "_gc._tcp.$DOMAIN" 2>/dev/null
    } > "$OUT/dns_ad_records.txt"
fi

# ------------------------------------------------------------
# Kerberos / LDAP / SMB discovery
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1 && [[ -n "$DC_IP" ]]; then
    log "Enumerating common domain-controller services..."

    nmap -Pn -n -sV \
        -p 53,88,135,139,389,445,464,636,3268,3269 \
        --script \
            ldap-rootdse,\
            smb-os-discovery,\
            smb2-security-mode,\
            smb2-capabilities \
        "$DC_IP" \
        -oN "$OUT/dc_services.txt" \
        2>&1 || true
fi

# ------------------------------------------------------------
# LDAP RootDSE
# ------------------------------------------------------------

if command -v ldapsearch >/dev/null 2>&1; then
    LDAP_TARGET="${DC_IP:-$DOMAIN}"

    log "Querying LDAP RootDSE..."

    ldapsearch \
        -x \
        -H "ldap://$LDAP_TARGET" \
        -s base \
        -b "" \
        namingContexts defaultNamingContext rootDomainNamingContext \
        > "$OUT/ldap_rootdse.txt" 2>&1 || true
else
    warn "ldapsearch not installed; skipping LDAP query."
fi

# ------------------------------------------------------------
# Kerberos metadata
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1 && [[ -n "$DC_IP" ]]; then
    log "Collecting Kerberos service metadata..."

    nmap -Pn -n \
        -p 88,464 \
        -sV \
        "$DC_IP" \
        -oN "$OUT/kerberos.txt" \
        2>&1 || true
fi

# ------------------------------------------------------------
# NetBIOS / SMB domain information
# ------------------------------------------------------------

if [[ -n "$DC_IP" ]] && command -v nmblookup >/dev/null 2>&1; then
    log "Collecting NetBIOS domain information..."

    nmblookup -A "$DC_IP" > "$OUT/netbios.txt" 2>&1 || true
fi

# ------------------------------------------------------------
# BloodHound availability check
# ------------------------------------------------------------

if command -v bloodhound-python >/dev/null 2>&1; then
    {
        echo "bloodhound-python is installed."
        echo "Run collection only after confirming authorized scope and"
        echo "having appropriate credentials for the assessment."
        echo
        bloodhound-python --help 2>&1 | head -n 80
    } > "$OUT/bloodhound_available.txt"
else
    echo "bloodhound-python is not installed." > "$OUT/bloodhound_available.txt"
fi

# ------------------------------------------------------------
# Impacket availability
# ------------------------------------------------------------

if command -v impacket-GetADUsers >/dev/null 2>&1; then
    echo "Impacket AD tooling is installed." > "$OUT/impacket_available.txt"
else
    echo "Impacket AD tooling not found." > "$OUT/impacket_available.txt"
fi

# ------------------------------------------------------------
# Create AD attack-surface index
# ------------------------------------------------------------

log "Creating AD attack-surface index..."

{
    echo "============================================================"
    echo "AD ATTACK-SURFACE INDICATORS"
    echo "============================================================"

    grep -RhiE \
        'defaultNamingContext|namingContexts|rootDomain|ldap|kerberos|domain|domain controller|global catalog|SMB|NetBIOS|389|636|3268|3269|88|464' \
        "$OUT"/*.txt \
        2>/dev/null |
        head -n 1500 || true

} > "$OUT/ad_attack_surface.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

{
    echo "============================================================"
    echo "             ACTIVE DIRECTORY RECON SUMMARY"
    echo "============================================================"
    echo "Domain: $DOMAIN"
    echo "DC IP : ${DC_IP:-not supplied}"
    echo "Date  : $(date)"
    echo

    echo "DNS / AD records:"
    cat "$OUT/dns_ad_records.txt" 2>/dev/null || true

    echo
    echo "Attack-surface indicators:"
    cat "$OUT/ad_attack_surface.txt" 2>/dev/null || true

    echo
    echo "IMPORTANT:"
    echo "This module performs read-only AD reconnaissance. Do not"
    echo "attempt credential attacks or exploit domain services unless"
    echo "explicitly authorized by the assessment scope."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "============================================================"

} > "$OUT/AD_RECON_SUMMARY.txt"

ok "Active Directory reconnaissance completed."
ok "Results: $OUT"