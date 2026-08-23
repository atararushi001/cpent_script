#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - AD Domain-Wide Attack Surface Matrix Compiler
#
# Usage:
#   ./ad_attack_surface.sh <DOMAIN> <TARGET_DIRECTORY> [DC_HOST]
#
# Consolidates the outputs of the other AD enumeration modules
# (ad_recon.sh, ad_users_groups.sh, ad_spn_audit.sh,
# ad_delegation_audit.sh, ad_gpo_audit.sh) into a single
# domain-wide attack-surface matrix and recommended next steps.
# Run those modules first - this only aggregates what they
# already collected under $TARGET_DIRECTORY/ad/.
#
# Authorized AD assessment environments only. Read-only
# aggregation; performs no enumeration or attacks of its own.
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

AD_DIR="$TARGET_DIR/ad"
OUT="$AD_DIR/03_attack_surface"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }
hit(){ echo -e "${RED}[!!!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "         AD DOMAIN-WIDE ATTACK SURFACE MATRIX"
echo "============================================================"
echo -e "${NC}"
echo "Domain: $DOMAIN"
echo "DC    : ${DC_HOST:-not supplied}"
echo "Output: $OUT"
echo

count_lines() {
    # Count non-empty data lines in a file, or 0 if the file is
    # missing/empty - used for rollup counts in the matrix below.
    local f="$1"
    [[ -f "$f" ]] && grep -c '[^[:space:]]' "$f" 2>/dev/null || echo 0
}

# ------------------------------------------------------------
# Pull counts from each phase's output, if that phase has run
# ------------------------------------------------------------

USERS_FILE="$AD_DIR/02_users_groups/ldap_users.txt"
GROUPS_FILE="$AD_DIR/02_users_groups/ldap_groups.txt"
COMPUTERS_FILE="$AD_DIR/02_users_groups/ldap_computers.txt"
PRIV_GROUPS_FILE="$AD_DIR/02_users_groups/privileged_groups.txt"
SPN_FILE="$AD_DIR/04_spn_audit/spn_inventory.txt"
DELEGATION_FILE="$AD_DIR/05_delegation_audit/delegation_attributes.txt"
TRUST_FILE="$AD_DIR/05_delegation_audit/trust_objects.txt"
GPO_FILE="$AD_DIR/06_gpo_audit/gpo_objects.txt"
RECON_SURFACE_FILE="$AD_DIR/01_recon/ad_attack_surface.txt"

USER_COUNT=$(grep -ci '^sAMAccountName:' "$USERS_FILE" 2>/dev/null || echo 0)
GROUP_COUNT=$(grep -ci '^cn:' "$GROUPS_FILE" 2>/dev/null || echo 0)
COMPUTER_COUNT=$(grep -ci '^cn:' "$COMPUTERS_FILE" 2>/dev/null || echo 0)
PRIV_GROUP_COUNT=$(count_lines "$PRIV_GROUPS_FILE")
SPN_COUNT=$(grep -ci '^servicePrincipalName:' "$SPN_FILE" 2>/dev/null || echo 0)
DELEGATION_COUNT=$(grep -ci '^sAMAccountName:\|^cn:' "$DELEGATION_FILE" 2>/dev/null || echo 0)
TRUST_COUNT=$(grep -ci '^cn:' "$TRUST_FILE" 2>/dev/null || echo 0)
GPO_COUNT=$(grep -ci '^displayName:' "$GPO_FILE" 2>/dev/null || echo 0)

MISSING_PHASES=()
[[ -f "$USERS_FILE" ]]      || MISSING_PHASES+=("ad_users_groups.sh")
[[ -f "$SPN_FILE" ]]        || MISSING_PHASES+=("ad_spn_audit.sh")
[[ -f "$DELEGATION_FILE" ]] || MISSING_PHASES+=("ad_delegation_audit.sh")
[[ -f "$GPO_FILE" ]]        || MISSING_PHASES+=("ad_gpo_audit.sh")

if [[ ${#MISSING_PHASES[@]} -gt 0 ]]; then
    warn "Some enumeration phases haven't run yet - matrix will be partial:"
    for m in "${MISSING_PHASES[@]}"; do
        echo "    missing: $m"
    done
    echo
fi

# ------------------------------------------------------------
# Build the matrix
# ------------------------------------------------------------

log "Building attack surface matrix..."

MATRIX="$OUT/attack_surface_matrix.txt"
{
    printf "%-32s %s\n" "Indicator" "Count"
    printf "%-32s %s\n" "--------------------------------" "-----"
    printf "%-32s %s\n" "Domain users" "$USER_COUNT"
    printf "%-32s %s\n" "Domain groups" "$GROUP_COUNT"
    printf "%-32s %s\n" "Domain computers" "$COMPUTER_COUNT"
    printf "%-32s %s\n" "Privileged-group hits" "$PRIV_GROUP_COUNT"
    printf "%-32s %s\n" "Accounts/computers with SPNs" "$SPN_COUNT"
    printf "%-32s %s\n" "Delegation-related objects" "$DELEGATION_COUNT"
    printf "%-32s %s\n" "Trust objects" "$TRUST_COUNT"
    printf "%-32s %s\n" "Group Policy Objects" "$GPO_COUNT"
} > "$MATRIX"

cat "$MATRIX"
echo

# ------------------------------------------------------------
# Recommended next steps, driven by what the matrix found
# ------------------------------------------------------------

log "Deriving recommended next steps..."

RECOMMENDATIONS="$OUT/recommended_next_steps.txt"
{
    echo "RECOMMENDED NEXT STEPS"
    echo "======================"
    echo

    if [[ "$SPN_COUNT" -gt 0 ]]; then
        echo "[ ] $SPN_COUNT SPN(s) found -> Kerberoast candidates:"
        echo "      ./modules/ad/ad_attack_helper.sh kerberoast"
    fi

    if [[ "$DELEGATION_COUNT" -gt 0 ]]; then
        echo "[ ] $DELEGATION_COUNT delegation-related object(s) -> review for"
        echo "    unconstrained/constrained/RBCD abuse:"
        echo "      ./modules/ad/ad_full_attack.sh <DC_IP> $DOMAIN <USER> <PASS>  # phase 8"
    fi

    if [[ "$PRIV_GROUP_COUNT" -gt 0 ]]; then
        echo "[ ] Privileged group membership found -> map with BloodHound/PowerView:"
        echo "      ./modules/ad/bloodhound_helper.sh $DOMAIN <DC_HOST> <USER> <OUT_DIR>"
        echo "      ./modules/ad/adrecon_powerview_helper.sh powerview"
    fi

    if [[ "$TRUST_COUNT" -gt 0 ]]; then
        echo "[ ] $TRUST_COUNT trust object(s) found -> check trust direction for"
        echo "    cross-domain/forest lateral movement scope."
    fi

    if [[ "$GPO_COUNT" -gt 0 ]]; then
        echo "[ ] $GPO_COUNT GPO(s) enumerated -> review links to privileged OUs:"
        echo "      ./modules/ad/ad_gpo_audit.sh $DOMAIN $TARGET_DIR ${DC_HOST}"
    fi

    if [[ "$USER_COUNT" -eq 0 && "$SPN_COUNT" -eq 0 && "$GPO_COUNT" -eq 0 ]]; then
        echo "[ ] No enumeration data found yet - run the phase modules first:"
        echo "      ./modules/ad/ad_recon.sh $DOMAIN $TARGET_DIR ${DC_HOST}"
        echo "      ./modules/ad/ad_users_groups.sh $DOMAIN $TARGET_DIR ${DC_HOST}"
        echo "      ./modules/ad/ad_spn_audit.sh $DOMAIN $TARGET_DIR ${DC_HOST}"
        echo "      ./modules/ad/ad_delegation_audit.sh $DOMAIN $TARGET_DIR ${DC_HOST}"
        echo "      ./modules/ad/ad_gpo_audit.sh $DOMAIN $TARGET_DIR ${DC_HOST}"
    fi
} > "$RECOMMENDATIONS"

cat "$RECOMMENDATIONS"

# ------------------------------------------------------------
# Summary (this is the file final_report.sh consolidates into
# section 7 "Active Directory Assessment" - keep the path/name
# stable)
# ------------------------------------------------------------

{
    echo "============================================================"
    echo "        AD DOMAIN-WIDE ATTACK SURFACE SUMMARY"
    echo "============================================================"
    echo "Domain: $DOMAIN"
    echo "DC    : ${DC_HOST:-not supplied}"
    echo "Date  : $(date)"
    echo

    echo "Attack surface matrix:"
    cat "$MATRIX"

    echo
    cat "$RECOMMENDATIONS"

    if [[ -f "$RECON_SURFACE_FILE" ]]; then
        echo
        echo "Raw indicators from ad_recon.sh:"
        cat "$RECON_SURFACE_FILE"
    fi

    echo
    echo "IMPORTANT:"
    echo "This is a rollup of prior enumeration output, not proof of an"
    echo "exploitable path. Validate every recommendation manually."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "============================================================"

} > "$OUT/AD_ATTACK_SURFACE_SUMMARY.txt"

ok "AD attack surface matrix compiled."
ok "Results: $OUT"
