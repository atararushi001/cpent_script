#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Credential / Hash Identification
#
# Usage:
#   ./credential_discovery.sh <SEARCH_ROOT> <OUTPUT_DIR>
#
# Example:
#   ./credential_discovery.sh /tmp/loot output/10.10.10.25/credentials
#
# Authorized assessment/lab environments only.
# Identification and evidence collection only.
# Does NOT crack passwords or perform credential attacks.
# Values are redacted in the report where practical.
# ============================================================

set -u
set -o pipefail

SEARCH_ROOT="${1:-}"
OUT="${2:-}"

if [[ -z "$SEARCH_ROOT" || -z "$OUT" ]]; then
    echo "Usage: $0 <SEARCH_ROOT> <OUTPUT_DIR>"
    exit 1
fi

mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}============================================================"
echo "             CREDENTIAL / HASH IDENTIFICATION"
echo -e "============================================================${NC}"
echo "Search root: $SEARCH_ROOT"
echo "Output     : $OUT"
echo

if [[ ! -d "$SEARCH_ROOT" ]]; then
    warn "Search root does not exist."
    exit 1
fi

# ------------------------------------------------------------
# Candidate filenames
# ------------------------------------------------------------

log "Finding credential/configuration file candidates..."

find "$SEARCH_ROOT" -type f \
    \( \
        -iname ".env" -o \
        -iname "*.env" -o \
        -iname "*.ini" -o \
        -iname "*.conf" -o \
        -iname "*.config" -o \
        -iname "*.cnf" -o \
        -iname "*credential*" -o \
        -iname "*password*" -o \
        -iname "*secret*" -o \
        -iname "*shadow*" -o \
        -iname "*passwd*" -o \
        -iname "*config*" \
    \) \
    -print 2>/dev/null |
    sort -u > "$OUT/credential_file_candidates.txt"

# ------------------------------------------------------------
# Hash format identification
# ------------------------------------------------------------

log "Identifying hash-like strings..."

HASHES="$OUT/hash_candidates.txt"
: > "$HASHES"

# Common hash formats. Only the hash/type is reported.
grep -RhoE \
    '\$2[aby]\$[0-9]{2}\$[./A-Za-z0-9]{53}|\$6\$[^[:space:]:]{1,32}\$[./A-Za-z0-9]{20,}|[0-9a-fA-F]{32}|[0-9a-fA-F]{40}|[0-9a-fA-F]{64}' \
    "$SEARCH_ROOT" \
    2>/dev/null |
    sort -fu |
    head -n 5000 |
    while IFS= read -r HASH; do
        case "$HASH" in
            \$2a\$*|\$2b\$*|\$2y\$*)
                echo "bcrypt-like"
                ;;
            \$6\$*)
                echo "sha512-crypt-like"
                ;;
            ????????*)
                case "${#HASH}" in
                    32) echo "32-hex (MD5-like; verify context)" ;;
                    40) echo "40-hex (SHA1-like; verify context)" ;;
                    64) echo "64-hex (SHA256-like; verify context)" ;;
                esac
                ;;
        esac
    done |
    sort | uniq -c > "$HASHES"

# ------------------------------------------------------------
# Credential keyword locations
# ------------------------------------------------------------

log "Locating credential-related fields without dumping secret values..."

KEYWORDS="$OUT/credential_indicators.txt"

grep -RniE \
    '(^|[[:space:]]|["'\''])(password|passwd|pwd|username|user|secret|token|api[_-]?key|access[_-]?key|private[_-]?key|client[_-]?secret)([[:space:]]*[:=])' \
    "$SEARCH_ROOT" \
    2>/dev/null |
    sed -E 's/([Pp]assword|[Pp]asswd|[Pp]wd|[Ss]ecret|[Tt]oken|[Aa][Pp][Ii][_ -]?[Kk]ey|[Aa]ccess[_ -]?[Kk]ey|[Cc]lient[_ -]?[Ss]ecret)([[:space:]]*[:=][[:space:]]*)[^,;[:space:]}]*/\1\2[REDACTED]/g' |
    head -n 3000 > "$KEYWORDS" || true

# ------------------------------------------------------------
# SSH/private key indicators
# ------------------------------------------------------------

log "Checking for private-key indicators..."

grep -RniE \
    '-----BEGIN (RSA|DSA|EC|OPENSSH|PRIVATE) KEY-----|id_rsa|id_ed25519|id_ecdsa' \
    "$SEARCH_ROOT" \
    2>/dev/null |
    sed -E 's/-----BEGIN ([A-Z0-9 -]+) KEY-----/[PRIVATE KEY REDACTED]/g' |
    head -n 1000 > "$OUT/private_key_indicators.txt" || true

# ------------------------------------------------------------
# Database credential indicators
# ------------------------------------------------------------

log "Checking database connection-string indicators..."

grep -RniE \
    'mysql://|postgres(ql)?://|mongodb(\+srv)?://|redis://|jdbc:[a-z]+://|Server=.*(User|Uid)=.*(Password|Pwd)=' \
    "$SEARCH_ROOT" \
    2>/dev/null |
    sed -E 's#(://[^:/@]+):[^@]+@#\1:[REDACTED]@#g; s/(Password|Pwd)=([^;[:space:]]+)/\1=[REDACTED]/Ig' |
    head -n 2000 > "$OUT/database_credential_indicators.txt" || true

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

{
    echo "============================================================"
    echo "          CREDENTIAL / HASH IDENTIFICATION SUMMARY"
    echo "============================================================"
    echo "Search root: $SEARCH_ROOT"
    echo "Date: $(date)"
    echo

    echo "Credential/config file candidates:"
    cat "$OUT/credential_file_candidates.txt"

    echo
    echo "Hash format counts:"
    cat "$OUT/hash_candidates.txt"

    echo
    echo "Credential-related indicators:"
    cat "$OUT/credential_indicators.txt"

    echo
    echo "Private-key indicators:"
    cat "$OUT/private_key_indicators.txt"

    echo
    echo "Database credential indicators:"
    cat "$OUT/database_credential_indicators.txt"

    echo
    echo "IMPORTANT:"
    echo "This module identifies credential material and hash formats."
    echo "It intentionally does not crack passwords, spray credentials,"
    echo "or authenticate to discovered services."
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo
    echo "============================================================"

} > "$OUT/CREDENTIAL_DISCOVERY_SUMMARY.txt"

ok "Credential/hash identification completed."
ok "Results: $OUT"