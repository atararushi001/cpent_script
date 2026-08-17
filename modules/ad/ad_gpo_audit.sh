#!/usr/bin/env bash
# CPENT Toolkit - Active Directory GPO Audit
# Authorized AD assessment environments only. Read-only enumeration.

set -u
set -o pipefail

DOMAIN="${1:-}"
TARGET_DIR="${2:-}"
DC_HOST="${3:-}"

if [[ -z "$DOMAIN" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <DOMAIN> <TARGET_DIRECTORY> [DC_HOST]"
    exit 1
fi

OUT="$TARGET_DIR/ad/06_gpo_audit"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

BASE_DN="DC=$(printf '%s' "$DOMAIN" | sed 's/\./,DC=/g')"
LDAP_TARGET="${DC_HOST:-$DOMAIN}"

if [[ -f "$TARGET_DIR/ad/02_users_groups/base_dn.txt" ]]; then
    FOUND_DN="$(cat "$TARGET_DIR/ad/02_users_groups/base_dn.txt" 2>/dev/null || true)"
    [[ -n "$FOUND_DN" ]] && BASE_DN="$FOUND_DN"
fi

if ! command -v ldapsearch >/dev/null 2>&1; then
    warn "ldapsearch is not installed."
    exit 1
fi

log "Enumerating Group Policy Objects..."
ldapsearch -x -H "ldap://$LDAP_TARGET" \
    -b "CN=Policies,CN=System,$BASE_DN" \
    '(objectClass=groupPolicyContainer)' \
    displayName name gPCFileSysPath versionNumber flags \
    > "$OUT/gpo_objects.txt" 2>&1 || true

log "Enumerating Organizational Units..."
ldapsearch -x -H "ldap://$LDAP_TARGET" \
    -b "$BASE_DN" \
    '(objectClass=organizationalUnit)' \
    ou distinguishedName gPLink gPOptions \
    > "$OUT/ous.txt" 2>&1 || true

{
    echo "GPO INDICATORS"
    grep -Ehi '^displayName:|^name:|^gPCFileSysPath:|^versionNumber:|^flags:' "$OUT/gpo_objects.txt" 2>/dev/null || true
    echo
    echo "OU / GPO LINK INDICATORS"
    grep -Ehi '^ou:|^distinguishedName:|^gPLink:|^gPOptions:' "$OUT/ous.txt" 2>/dev/null || true
} > "$OUT/gpo_index.txt"

cat > "$OUT/manual_review.txt" <<EOF
AD GPO MANUAL REVIEW
====================
Domain: $DOMAIN

Review:
[ ] GPOs applied to privileged/admin OUs.
[ ] GPO links and inheritance.
[ ] SYSVOL/GPO path accessibility in authorized scope.
[ ] Security-policy settings that affect authentication or execution.
[ ] Unexpected or legacy GPOs.
[ ] Whether any identified misconfiguration is actually exploitable.

Enumeration only. Do not modify GPOs.
EOF

{
    echo "AD GPO AUDIT SUMMARY"
    echo "Domain: $DOMAIN"
    echo "Date: $(date)"
    echo
    cat "$OUT/gpo_index.txt"
    echo
    cat "$OUT/manual_review.txt"
} > "$OUT/AD_GPO_AUDIT_SUMMARY.txt"

ok "AD GPO audit completed: $OUT"