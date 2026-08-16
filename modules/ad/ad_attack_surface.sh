


#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Active Directory User / Group Enumeration
#
# Usage:
#   ./ad_users_groups.sh <DOMAIN> <TARGET_DIRECTORY> [DC_IP]
#
# Authorized AD assessment environments only.
# Read-only enumeration; no password attacks or exploitation.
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

OUT="$TARGET_DIR/ad/02_users_groups"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}============================================================"
echo "              AD USER / GROUP ENUMERATION"
echo -e "============================================================${NC}"
echo "Domain: $DOMAIN"
echo "DC: ${DC_IP:-not supplied}"
echo "Output: $OUT"
echo

LDAP_TARGET="${DC_IP:-$DOMAIN}"

# ------------------------------------------------------------
# LDAP RootDSE / naming context
# ------------------------------------------------------------

if command -v ldapsearch >/dev/null 2>&1; then
    log "Collecting LDAP naming context..."

    ldapsearch -x \
        -H "ldap://$LDAP_TARGET" \
        -s base \
        -b "" \
        namingContexts defaultNamingContext rootDomainNamingContext \
        > "$OUT/ldap_context.txt" 2>&1 || true

    BASE_DN="$(
        grep -i '^defaultNamingContext:' "$OUT/ldap_context.txt" |
        head -n 1 |
        cut -d' ' -f2-
    )"

    if [[ -z "$BASE_DN" ]]; then
        BASE_DN="DC=$(printf '%s' "$DOMAIN" | sed 's/\./,DC=/g')"
    fi

    echo "$BASE_DN" > "$OUT/base_dn.txt"

    log "Enumerating directory users..."

    ldapsearch -x \
        -H "ldap://$LDAP_TARGET" \
        -b "$BASE_DN" \
        '(&(objectCategory=person)(objectClass=user))' \
        sAMAccountName userPrincipalName displayName memberOf description \
        > "$OUT/ldap_users.txt" 2>&1 || true

    log "Enumerating groups..."

    ldapsearch -x \
        -H "ldap://$LDAP_TARGET" \
        -b "$BASE_DN" \
        '(objectClass=group)' \
        cn description member memberOf \
        > "$OUT/ldap_groups.txt" 2>&1 || true

    log "Enumerating computers..."

    ldapsearch -x \
        -H "ldap://$LDAP_TARGET" \
        -b "$BASE_DN" \
        '(objectClass=computer)' \
        cn dNSHostName operatingSystem operatingSystemVersion \
        > "$OUT/ldap_computers.txt" 2>&1 || true
else
    warn "ldapsearch is not installed; LDAP enumeration skipped."
fi

# ------------------------------------------------------------
# Impacket GetADUsers / GetADComputers if available
# ------------------------------------------------------------

if command -v impacket-GetADUsers >/dev/null 2>&1; then
    log "Checking Impacket AD user enumeration availability..."
    echo "Impacket GetADUsers is installed." > "$OUT/impacket_tools.txt"
    echo "Use only with credentials explicitly authorized by the assessment scope." >> "$OUT/impacket_tools.txt"
else
    echo "Impacket GetADUsers not installed." > "$OUT/impacket_tools.txt"
fi

# ------------------------------------------------------------
# Kerberos service/account indicators from LDAP output
# ------------------------------------------------------------

log "Extracting account and group indicators..."

{
    echo "=== USERNAMES ==="
    grep -i '^sAMAccountName:' "$OUT/ldap_users.txt" 2>/dev/null |
        sort -fu || true

    echo
    echo "=== USER PRINCIPAL NAMES ==="
    grep -i '^userPrincipalName:' "$OUT/ldap_users.txt" 2>/dev/null |
        sort -fu || true

    echo
    echo "=== GROUPS ==="
    grep -i '^cn:' "$OUT/ldap_groups.txt" 2>/dev/null |
        sort -fu || true

    echo
    echo "=== DESCRIPTIONS ==="
    grep -i '^description:' "$OUT/ldap_users.txt" "$OUT/ldap_groups.txt" 2>/dev/null |
        head -n 500 || true

} > "$OUT/account_group_index.txt"

# ------------------------------------------------------------
# Interesting privileged groups
# ------------------------------------------------------------

log "Checking privileged-group indicators..."

{
    echo "Potentially privileged/interesting groups:"
    grep -Ehi \
        'Domain Admins|Enterprise Admins|Administrators|Account Operators|Backup Operators|Server Operators|DnsAdmins|Print Operators|Remote Desktop Users|Remote Management Users|Schema Admins|Group Policy Creator Owners' \
        "$OUT/ldap_groups.txt" \
        2>/dev/null |
        sort -fu || true
} > "$OUT/privileged_groups.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

{
    echo "============================================================"
    echo "             AD USER / GROUP ENUM SUMMARY"
    echo "============================================================"
    echo "Domain: $DOMAIN"
    echo "DC: ${DC_IP:-not supplied}"
    echo "Date: $(date)"
    echo

    echo "Base DN:"
    cat "$OUT/base_dn.txt" 2>/dev/null || true

    echo
    echo "Account/group index:"
    cat "$OUT/account_group_index.txt" 2>/dev/null || true

    echo
    echo "Privileged-group indicators:"
    cat "$OUT/privileged_groups.txt" 2>/dev/null || true

    echo
    echo "IMPORTANT:"
    echo "Treat discovered users/groups as assessment data. Do not"
    echo "perform password spraying or credential attacks unless the"
    echo "written assessment scope explicitly permits them."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "============================================================"

} > "$OUT/AD_USERS_GROUPS_SUMMARY.txt"

ok "AD user/group enumeration completed."
ok "Results: $OUT"