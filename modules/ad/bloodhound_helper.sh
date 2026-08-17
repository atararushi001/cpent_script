#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - BloodHound / AD Collection Helper
#
# Usage:
#   ./bloodhound_helper.sh <DOMAIN> <DC_HOST> <USERNAME> <OUTPUT_DIR>
#
# Authorized AD assessment environments only.
# This helper performs/readies directory reconnaissance only.
# It does not perform password attacks, credential spraying,
# ticket attacks, DCSync, or exploitation.
#
# Requires:
#   bloodhound-python
# ============================================================

set -u
set -o pipefail

DOMAIN="${1:-}"
DC_HOST="${2:-}"
USERNAME="${3:-}"
OUT="${4:-}"

if [[ -z "$DOMAIN" || -z "$DC_HOST" || -z "$USERNAME" || -z "$OUT" ]]; then
    echo "Usage: $0 <DOMAIN> <DC_HOST> <USERNAME> <OUTPUT_DIR>"
    exit 1
fi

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
echo "              BLOODHOUND / AD COLLECTION HELPER"
echo "============================================================"
echo -e "${NC}"

echo "Domain : $DOMAIN"
echo "DC     : $DC_HOST"
echo "User   : $USERNAME"
echo "Output : $OUT"
echo

if ! command -v bloodhound-python >/dev/null 2>&1; then
    warn "bloodhound-python is not installed."
    echo "Install it in your authorized assessment environment."
    exit 1
fi

# ------------------------------------------------------------
# Generate an explicit collection command
# ------------------------------------------------------------

COMMAND_FILE="$OUT/bloodhound_command.txt"

cat > "$COMMAND_FILE" <<EOF
# Authorized AD collection command
# Review scope before execution.
#
# Standard collection:
bloodhound-python -u '$USERNAME' -d '$DOMAIN' -ns '$DC_HOST' -dc '$DC_HOST' -c Default -op '$OUT'
#
# Broader collection (only when explicitly in scope):
# bloodhound-python -u '$USERNAME' -d '$DOMAIN' -ns '$DC_HOST' -dc '$DC_HOST' -c All -op '$OUT'
EOF

ok "BloodHound collection command written to:"
echo "  $COMMAND_FILE"

# ------------------------------------------------------------
# Collect local environment indicators
# ------------------------------------------------------------

log "Collecting AD environment hints..."

{
    echo "=== DOMAIN ==="
    echo "$DOMAIN"
    echo
    echo "=== DC ==="
    echo "$DC_HOST"
    echo
    echo "=== DNS LDAP SRV ==="
    if command -v dig >/dev/null 2>&1; then
        dig +short SRV "_ldap._tcp.dc._msdcs.$DOMAIN" 2>/dev/null || true
    fi
    echo
    echo "=== KERBEROS SRV ==="
    if command -v dig >/dev/null 2>&1; then
        dig +short SRV "_kerberos._tcp.$DOMAIN" 2>/dev/null || true
    fi
} > "$OUT/ad_environment.txt"

# ------------------------------------------------------------
# Result inventory helper
# ------------------------------------------------------------

{
    echo "BLOODHOUND COLLECTION STATUS"
    echo "============================"
    echo "Domain: $DOMAIN"
    echo "DC: $DC_HOST"
    echo
    echo "Generated files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "After authorized collection, review .json/.zip output in"
    echo "BloodHound and document relevant attack paths manually."
} > "$OUT/BLOODHOUND_HELPER_SUMMARY.txt"

ok "BloodHound helper completed."
ok "Results: $OUT"