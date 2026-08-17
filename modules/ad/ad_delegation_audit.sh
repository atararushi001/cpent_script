#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - AD Delegation / Trust Audit
#
# Usage:
#   ./ad_delegation_audit.sh <DOMAIN> <TARGET_DIRECTORY> [DC_HOST]
#
# Authorized AD assessment environments only.
# Read-only enumeration/triage. No ticket attacks, DCSync,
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

OUT="$TARGET_DIR/ad/05_delegation_audit"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "             AD DELEGATION / TRUST AUDIT"
echo "============================================================"
echo -e "${NC}"
echo "Domain: $DOMAIN"
echo "DC    : ${DC_HOST:-not supplied}"
echo "Output: $OUT"
echo

LDAP_TARGET="${DC_HOST:-$DOMAIN}"
BASE_DN="DC=$(printf '%s' "$DOMAIN" | sed 's/\./,DC=/g')"

if [[ -f "$TARGET_DIR/ad/02_users_groups/base_dn.txt" ]]; then
    FOUND_DN="$(cat "$TARGET_DIR/ad/02_users_groups/base_dn.txt" 2>/dev/null || true)"
    [[ -n "$FOUND_DN" ]] && BASE_DN="$FOUND_DN"
fi

if ! command -v ldapsearch >/dev/null 2>&1; then
    warn "ldapsearch is not installed."
    exit 1
fi

# ------------------------------------------------------------
# Delegation-related attributes
# ------------------------------------------------------------

log "Querying delegation-related AD attributes..."

ldapsearch -x \
    -H "ldap://$LDAP_TARGET" \
    -b "$BASE_DN" \
    '(|(msDS-AllowedToDelegateTo=*)(msDS-AllowedToActOnBehalfOfOtherIdentity=*)(userAccountControl:1.2.840.113556.1.4.803:=16777216)(msDS-TrustedForDelegation=TRUE))' \
    sAMAccountName cn dNSHostName userAccountControl \
    msDS-AllowedToDelegateTo msDS-AllowedToActOnBehalfOfOtherIdentity \
    > "$OUT/delegation_attributes.txt" 2>&1 || true

# ------------------------------------------------------------
# Trust objects
# ------------------------------------------------------------

log "Enumerating domain trust objects..."

ldapsearch -x \
    -H "ldap://$LDAP_TARGET" \
    -b "$BASE_DN" \
    '(objectClass=trustedDomain)' \
    cn trustDirection trustType trustAttributes flatName securityIdentifier \
    > "$OUT/trust_objects.txt" 2>&1 || true

# ------------------------------------------------------------
# Extract indicators
# ------------------------------------------------------------

log "Creating delegation/trust indicator index..."

{
    echo "============================================================"
    echo "DELEGATION INDICATORS"
    echo "============================================================"

    grep -Ehi \
        '^sAMAccountName:|^cn:|^dNSHostName:|^userAccountControl:|^msDS-AllowedToDelegateTo:|^msDS-AllowedToActOnBehalfOfOtherIdentity:' \
        "$OUT/delegation_attributes.txt" \
        2>/dev/null |
        head -n 3000 || true

    echo
    echo "============================================================"
    echo "TRUST INDICATORS"
    echo "============================================================"

    grep -Ehi \
        '^cn:|^trustDirection:|^trustType:|^trustAttributes:|^flatName:' \
        "$OUT/trust_objects.txt" \
        2>/dev/null |
        head -n 2000 || true

} > "$OUT/delegation_trust_index.txt"

# ------------------------------------------------------------
# Manual review checklist
# ------------------------------------------------------------

cat > "$OUT/manual_review.txt" <<EOF
AD DELEGATION / TRUST MANUAL REVIEW
===================================

Domain:
$DOMAIN

Review:
[ ] Accounts with constrained delegation targets.
[ ] Resources with resource-based constrained delegation attributes.
[ ] Unconstrained delegation indicators.
[ ] Cross-domain/forest trust objects.
[ ] Trust direction and attributes.
[ ] Whether the affected account/resource is privileged.
[ ] Whether the identified path is reachable from the current scope.
[ ] Whether ticket/delegation testing is explicitly permitted.

This module is reconnaissance/triage only.
EOF

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

{
    echo "============================================================"
    echo "             AD DELEGATION / TRUST SUMMARY"
    echo "============================================================"
    echo "Domain: $DOMAIN"
    echo "DC: ${DC_HOST:-not supplied}"
    echo "Date: $(date)"
    echo

    cat "$OUT/delegation_trust_index.txt"

    echo
    echo "Manual review:"
    cat "$OUT/manual_review.txt"

    echo
    echo "IMPORTANT:"
    echo "These are configuration indicators, not proof of an exploitable"
    echo "attack path. Validate the exact account, host and trust context."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "============================================================"

} > "$OUT/AD_DELEGATION_SUMMARY.txt"

ok "AD delegation/trust audit completed."
ok "Results: $OUT"