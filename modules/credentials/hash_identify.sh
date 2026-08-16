#!/usr/bin/env bash
# CPENT Toolkit - Hash Format Identifier
# Authorized assessment/lab environments only.
# Identification only - does not crack or attack hashes.

set -u
set -o pipefail

HASH_FILE="${1:-}"
OUT="${2:-}"

if [[ -z "$HASH_FILE" || -z "$OUT" ]]; then
    echo "Usage: $0 <HASH_FILE> <OUTPUT_DIR>"
    exit 1
fi

mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}============================================================"
echo "                  HASH FORMAT IDENTIFIER"
echo -e "============================================================${NC}"
echo "Input : $HASH_FILE"
echo "Output: $OUT"
echo

if [[ ! -f "$HASH_FILE" ]]; then
    warn "Hash file does not exist."
    exit 1
fi

INPUT="$OUT/normalized_hashes.txt"
sed '/^[[:space:]]*$/d' "$HASH_FILE" | sed 's/[[:space:]]*$//' | sort -u > "$INPUT"

REPORT="$OUT/hash_types.txt"
: > "$REPORT"

log "Identifying common hash formats..."

while IFS= read -r line; do
    [[ -z "$line" ]] && continue

    value="$line"
    type="unknown"

    if [[ "$line" == *:* ]]; then
        possible="${line#*:}"
        [[ -n "$possible" ]] && value="$possible"
    fi

    case "$value" in
        \$2a\$*|\$2b\$*|\$2y\$*) type="bcrypt" ;;
        \$1\$*) type="md5crypt" ;;
        \$5\$*) type="sha256crypt" ;;
        \$6\$*) type="sha512crypt" ;;
        \$argon2i\$*|\$argon2d\$*|\$argon2id\$*) type="Argon2" ;;
        \$apr1\$*) type="Apache APR1-MD5" ;;
        \$P\$*|\$H\$*) type="phpass/WordPress-style" ;;
        *)
            if [[ "$value" =~ ^[0-9a-fA-F]{32}$ ]]; then
                type="32-hex (MD5-like; context required)"
            elif [[ "$value" =~ ^[0-9a-fA-F]{40}$ ]]; then
                type="40-hex (SHA-1-like; context required)"
            elif [[ "$value" =~ ^[0-9a-fA-F]{64}$ ]]; then
                type="64-hex (SHA-256-like; context required)"
            elif [[ "$value" =~ ^[0-9a-fA-F]{96}$ ]]; then
                type="96-hex (SHA-384-like; context required)"
            elif [[ "$value" =~ ^[0-9a-fA-F]{128}$ ]]; then
                type="128-hex (SHA-512-like; context required)"
            elif [[ "$value" =~ ^[0-9A-Za-z./]{13}$ ]]; then
                type="DES crypt-like"
            else
                type="unknown"
            fi
            ;;
    esac

    printf '%s\t%s\n' "$type" "$line" >> "$REPORT"
done < "$INPUT"

{
    echo "============================================================"
    echo "                 HASH FORMAT SUMMARY"
    echo "============================================================"
    echo "Input: $HASH_FILE"
    echo "Date : $(date)"
    echo
    echo "Detected format counts:"
    cut -f1 "$REPORT" | sort | uniq -c | sort -nr
    echo
    echo "Detected entries:"
    cat "$REPORT"
    echo
    echo "IMPORTANT:"
    echo "Pattern-based identification can produce false positives."
    echo "Confirm the exact application, database, OS, or protocol format."
    echo "This module does not crack, brute-force, or authenticate with hashes."
    echo
    echo "============================================================"
} > "$OUT/HASH_IDENTIFY_SUMMARY.txt"

ok "Hash identification completed."
ok "Results: $OUT"