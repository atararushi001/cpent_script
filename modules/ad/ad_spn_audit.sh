#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Active Directory SPN Audit
#
# Usage:
#   ./ad_spn_audit.sh <DOMAIN> <TARGET_DIRECTORY> [DC_HOST]
#
# Authorized AD assessment environments only.
# Read-only enumeration/triage. No ticket requests, cracking,
# credential attacks, or exploitation are performed.
# ============================================================

set -u
set -o pipefail

DOMAIN="${1:-}"
TARGET_DIR="${2:-}"
DC_HOST="${3:-}"

if [[ -z "$DOMAIN" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <DOMAIN> <TARGET_DIRECTORY> [DC_HOST]"
    exit 1
fi

OUT="$TARGET_DIR/ad/04_spn_audit"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "                  ACTIVE DIRECTORY SPN AUDIT"
echo "============================================================"
echo -e "${NC}"
echo "Domain: $DOMAIN"
echo "DC    : ${DC_HOST:-not supplied}"
echo "Output: $OUT"
echo

LDAP_TARGET="${DC_HOST:-$DOMAIN}"

# ------------------------------------------------------------
# LDAP SPN enumeration
# ------------------------------------------------------------

if command -v ldapsearch >/dev/null 2>&1; then
    log "Querying LDAP for servicePrincipalName attributes..."

    BASE_DN="DC=$(printf '%s' "$DOMAIN" | sed 's/\./,DC=/g')"

    if [[ -f "$TARGET_DIR/ad/02_users_groups/base_dn.txt" ]]; then
        FOUND_DN="$(cat "$TARGET_DIR/ad/02_users_groups/base_dn.txt" 2>/dev/null || true)"
        [[ -n "$FOUND_DN" ]] && BASE_DN="$FOUND_DN"
    fi

    ldapsearch -x \
        -H "ldap://$LDAP_TARGET" \
        -b "$BASE_DN" \
        '(&(objectCategory=person)(servicePrincipalName=*))' \
        sAMAccountName userPrincipalName servicePrincipalName \
        > "$OUT/spn_accounts.txt" 2>&1 || true

    ldapsearch -x \
        -H "ldap://$LDAP_TARGET" \
        -b "$BASE_DN" \
        '(&(objectCategory=computer)(servicePrincipalName=*))' \
        cn dNSHostName servicePrincipalName \
        > "$OUT/spn_computers.txt" 2>&1 || true
else
    warn "ldapsearch is not installed; skipping LDAP SPN query."
fi

# ------------------------------------------------------------
# Extract SPNs and account names
# ------------------------------------------------------------

log "Building SPN inventory..."

{
    echo "============================================================"
    echo "SPN INVENTORY"
    echo "============================================================"

    grep -Ehi \
        '^sAMAccountName:|^userPrincipalName:|^cn:|^dNSHostName:|^servicePrincipalName:' \
        "$OUT/spn_accounts.txt" "$OUT/spn_computers.txt" \
        2>/dev/null |
        head -n 5000 || true

} > "$OUT/spn_inventory.txt"

# ------------------------------------------------------------
# Classify common service types
# ------------------------------------------------------------

log "Classifying common SPN service classes..."

{
    echo "HTTP:"
    grep -Ehi '^servicePrincipalName: HTTP/' "$OUT"/*.txt 2>/dev/null || true

    echo
    echo "MSSQL:"
    grep -Ehi '^servicePrincipalName: MSSQLSvc/' "$OUT"/*.txt 2>/dev/null || true

    echo
    echo "CIFS:"
    grep -Ehi '^servicePrincipalName: cifs/' "$OUT"/*.txt 2>/dev/null || true

    echo
    echo "LDAP:"
    grep -Ehi '^servicePrincipalName: ldap/' "$OUT"/*.txt 2>/dev/null || true

    echo
    echo "HOST:"
    grep -Ehi '^servicePrincipalName: host/' "$OUT"/*.txt 2>/dev/null || true

} > "$OUT/service_classes.txt"

# ------------------------------------------------------------
# Manual review queue
# ------------------------------------------------------------

{
    echo "SPN MANUAL REVIEW QUEUE"
    echo "======================="
    echo
    echo "Review:"
    echo "  [ ] Which SPNs belong to user/service accounts?"
    echo "  [ ] Which accounts are privileged or high-impact?"
    echo "  [ ] Which service classes are exposed?"
    echo "  [ ] Are duplicate/unusual SPNs present?"
    echo "  [ ] Is Kerberos attack testing explicitly permitted?"
    echo
    echo "This module does not request service tickets or attempt"
    echo "offline password cracking."
} > "$OUT/manual_review.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

{
    echo "============================================================"
    echo "                AD SPN AUDIT SUMMARY"
    echo "============================================================"
    echo "Domain: $DOMAIN"
    echo "DC: ${DC_HOST:-not supplied}"
    echo "Date: $(date)"
    echo

    echo "SPN inventory:"
    cat "$OUT/spn_inventory.txt"

    echo
    echo "Service classes:"
    cat "$OUT/service_classes.txt"

    echo
    echo "Manual review:"
    cat "$OUT/manual_review.txt"

    echo
    echo "IMPORTANT:"
    echo "SPN presence is an indicator for manual Kerberos assessment."
    echo "Do not treat it as proof of exploitable credentials."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "============================================================"

} > "$OUT/AD_SPN_AUDIT_SUMMARY.txt"

ok "AD SPN audit completed."
ok "Results: $OUT"