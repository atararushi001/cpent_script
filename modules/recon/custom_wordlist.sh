#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Custom Target Wordlist Generator
#
# Usage:
#   ./custom_wordlist.sh <TARGET_URL_OR_DOMAIN> [OUTPUT_DIR]
#
# Uses cewl, company name, and mutation rules to build a
# target-specific wordlist for smarter password attacks.
#
# Example:
#   ./custom_wordlist.sh http://corp.example.com ./wordlists
#   ./custom_wordlist.sh example.com ./wordlists
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

TARGET="${1:-}"
OUT="${2:-/tmp/wordlists_$(date +%s)}"

if [[ -z "$TARGET" ]]; then
    echo "Usage: $0 <TARGET_URL_OR_DOMAIN> [OUTPUT_DIR]"
    exit 1
fi

mkdir -p "$OUT"

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║         CUSTOM TARGET WORDLIST GENERATOR                ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Target : $TARGET"
echo "Output : $OUT"
echo

# Fix URL format
[[ "$TARGET" != http* ]] && TARGET_URL="http://$TARGET" || TARGET_URL="$TARGET"
DOMAIN=$(echo "$TARGET_URL" | sed 's|https\?://||' | cut -d/ -f1 | cut -d: -f1)
COMPANY=$(echo "$DOMAIN" | cut -d. -f1)

info "Domain  : $DOMAIN"
info "Company : $COMPANY"
echo

FINAL_LIST="$OUT/custom_wordlist.txt"
> "$FINAL_LIST"  # Reset

# ─────────────────────────────────────────────
# 1. CeWL — Web content word scraping
# ─────────────────────────────────────────────
info "=== CEWL: Scraping web content for words ==="
CEWL_FILE="$OUT/cewl_words.txt"

if command -v cewl >/dev/null 2>&1; then
    cewl "$TARGET_URL" \
        --depth 3 \
        --min_word_length 4 \
        --write "$CEWL_FILE" \
        --lowercase \
        2>/dev/null
    ok "cewl scraped $(wc -l < "$CEWL_FILE" 2>/dev/null) words → $CEWL_FILE"
    cat "$CEWL_FILE" >> "$FINAL_LIST"
else
    warn "cewl not installed: sudo apt install cewl"
    # Fallback: basic curl scrape
    curl -skL --max-time 15 "$TARGET_URL" 2>/dev/null | \
        grep -oP '[a-zA-Z]{4,}' | tr '[:upper:]' '[:lower:]' | sort -u > "$CEWL_FILE"
    ok "Basic word scrape: $(wc -l < "$CEWL_FILE" 2>/dev/null) words"
    cat "$CEWL_FILE" >> "$FINAL_LIST"
fi

# ─────────────────────────────────────────────
# 2. Company-specific mutations
# ─────────────────────────────────────────────
info "=== GENERATING COMPANY-SPECIFIC MUTATIONS ==="
MUTATIONS_FILE="$OUT/mutations.txt"

CURRENT_YEAR=$(date +%Y)
PREV_YEAR=$((CURRENT_YEAR - 1))
NEXT_YEAR=$((CURRENT_YEAR + 1))

{
    # Base company name variants
    echo "$COMPANY"
    echo "${COMPANY^}"        # Capitalized
    echo "${COMPANY^^}"       # UPPERCASE

    # Common corporate password patterns
    for base in "$COMPANY" "${COMPANY^}"; do
        echo "${base}123"
        echo "${base}1234"
        echo "${base}12345"
        echo "${base}@123"
        echo "${base}!123"
        echo "${base}#123"
        echo "${base}2024"
        echo "${base}2025"
        echo "${base}$CURRENT_YEAR"
        echo "${base}$PREV_YEAR"
        echo "${base}!"
        echo "${base}!!"
        echo "${base}@${CURRENT_YEAR}"
        echo "${base}Pass"
        echo "${base}pass"
        echo "${base}Pass1"
        echo "${base}Pass123"
        echo "${base}Password"
        echo "${base}password"
        echo "${base}Welcome1"
    done

    # Season + year combinations (common corporate)
    for season in Summer Winter Autumn Spring Fall; do
        echo "${season}${CURRENT_YEAR}"
        echo "${season}${PREV_YEAR}"
        echo "${season}${CURRENT_YEAR}!"
        echo "${season}${PREV_YEAR}!"
    done

    # Month patterns
    for month in January February March April May June July August September October November December; do
        echo "${month}${CURRENT_YEAR}"
        echo "${month}${PREV_YEAR}"
        echo "${month}${CURRENT_YEAR}!"
    done

    # Domain-based
    echo "$DOMAIN"
    echo "${DOMAIN//./_}"
    echo "${DOMAIN%.*}"  # strip TLD

    # Common defaults
    cat << 'DEFAULTS'
Password1
Password123
Welcome1
Welcome123
Admin123
Admin@123
P@ssw0rd
P@ssword1
Passw0rd!
Test1234
Test@1234
Change_me
changeme
letmein
qwerty123
abc123456
DEFAULTS

} | sort -u > "$MUTATIONS_FILE"

MUTATION_COUNT=$(wc -l < "$MUTATIONS_FILE")
ok "Generated $MUTATION_COUNT mutations → $MUTATIONS_FILE"
cat "$MUTATIONS_FILE" >> "$FINAL_LIST"

# ─────────────────────────────────────────────
# 3. L33t speak mutations on cewl words
# ─────────────────────────────────────────────
info "=== L33T SPEAK MUTATIONS ==="
LEET_FILE="$OUT/leet_mutations.txt"

python3 - "$CEWL_FILE" "$LEET_FILE" << 'PYEOF'
import sys

try:
    with open(sys.argv[1], 'r') as f:
        words = [w.strip() for w in f if len(w.strip()) >= 4]
except:
    words = []

LEET = {'a': '@', 'e': '3', 'i': '!', 'o': '0', 's': '$', 't': '7', 'l': '1'}

mutations = set()
for word in words[:200]:  # limit to top 200 words
    mutations.add(word)
    mutations.add(word.capitalize())
    mutations.add(word.upper())
    # Single leet sub
    for char, leet in LEET.items():
        mutations.add(word.replace(char, leet))
        mutations.add(word.capitalize().replace(char, leet))
    # With numbers/symbols
    for suffix in ['1', '12', '123', '!', '!1', '@2024']:
        mutations.add(word + suffix)
        mutations.add(word.capitalize() + suffix)

with open(sys.argv[2], 'w') as f:
    f.write('\n'.join(sorted(mutations)))

print(f"Generated {len(mutations)} l33t mutations")
PYEOF

cat "$LEET_FILE" >> "$FINAL_LIST" 2>/dev/null || true

# ─────────────────────────────────────────────
# 4. Username wordlist from company name
# ─────────────────────────────────────────────
info "=== USERNAME LIST GENERATION ==="
USER_FILE="$OUT/usernames.txt"

{
    # Generic admin accounts
    echo "admin"; echo "administrator"; echo "root"; echo "user"
    echo "service"; echo "backup"; echo "test"; echo "guest"
    echo "support"; echo "sysadmin"; echo "webmaster"; echo "operator"
    echo "developer"; echo "dev"; echo "api"; echo "deploy"
    # Company-based
    echo "$COMPANY"
    echo "${COMPANY}_admin"
    echo "admin_${COMPANY}"
    echo "${COMPANY}admin"
    echo "${COMPANY}user"
    echo "${COMPANY}srv"
    echo "it_${COMPANY}"
} | sort -u > "$USER_FILE"
ok "Username list → $USER_FILE ($(wc -l < "$USER_FILE") entries)"

# ─────────────────────────────────────────────
# 5. Combine and deduplicate
# ─────────────────────────────────────────────
info "=== DEDUPLICATING FINAL LIST ==="
sort -u "$FINAL_LIST" -o "$FINAL_LIST"
FINAL_COUNT=$(wc -l < "$FINAL_LIST")
ok "Final wordlist: $FINAL_COUNT unique words → $FINAL_LIST"

# ─────────────────────────────────────────────
# 6. hashcat rule generation
# ─────────────────────────────────────────────
info "=== USAGE EXAMPLES ==="
echo
echo "  # Password spray with custom list:"
echo "  hydra -L $USER_FILE -P $FINAL_LIST ssh://<TARGET>"
echo "  cme smb <TARGET> -u $USER_FILE -p $FINAL_LIST --continue-on-success"
echo
echo "  # With hashcat rules (add more mutations):"
echo "  hashcat -m 1000 hashes.txt $FINAL_LIST -r /usr/share/hashcat/rules/best64.rule"
echo
echo "  # Web login brute:"
echo "  ffuf -u http://<TARGET>/login -X POST -d 'user=USERW&pass=PASSW' -w $USER_FILE:USERW -w $FINAL_LIST:PASSW -fc 200"
echo

echo "============================================================"
echo "                  WORDLIST SUMMARY"
echo "============================================================"
echo "CeWL words         : $(wc -l < "$CEWL_FILE" 2>/dev/null)"
echo "Company mutations  : $MUTATION_COUNT"
echo "Username list      : $(wc -l < "$USER_FILE" 2>/dev/null)"
echo "Final wordlist     : $FINAL_COUNT unique words"
echo "Output directory   : $OUT"
echo "============================================================"

ok "Custom wordlist generation complete!"
