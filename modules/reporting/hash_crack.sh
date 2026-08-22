#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Hash Identification & Cracking Helper
#
# Usage:
#   ./hash_crack.sh <HASH_OR_FILE> [WORDLIST]
#
# Example:
#   ./hash_crack.sh '5f4dcc3b5aa765d61d8327deb882cf99'
#   ./hash_crack.sh ./hashes.txt /usr/share/wordlists/rockyou.txt
#   ./hash_crack.sh 'aad3b435b51404eeaad3b435b51404ee:31d6cfe...' # NTLM
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

INPUT="${1:-}"
WORDLIST="${2:-/usr/share/wordlists/rockyou.txt}"

if [[ -z "$INPUT" ]]; then
    echo "Usage: $0 <HASH_OR_FILE> [WORDLIST]"
    echo "  Examples:"
    echo "    $0 '5f4dcc3b5aa765d61d8327deb882cf99'"
    echo "    $0 hashes.txt /usr/share/wordlists/rockyou.txt"
    echo "    $0 '\$krb5tgs\$23\$*...'  # Kerberoast"
    exit 1
fi

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }
hit()  { echo -e "${RED}[!!!]${NC} $1"; }
label(){ echo -e "\n${CYAN}━━━ $1 ━━━${NC}"; }

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║         HASH IDENTIFICATION & CRACKING HELPER           ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"

# ─────────────────────────────────────────────
# Load hashes — from file or single hash
# ─────────────────────────────────────────────
HASH_FILE="/tmp/crack_input_$(date +%s).txt"

if [[ -f "$INPUT" ]]; then
    cp "$INPUT" "$HASH_FILE"
    HASH_COUNT=$(wc -l < "$HASH_FILE")
    info "Loaded $HASH_COUNT hashes from file: $INPUT"
else
    echo "$INPUT" > "$HASH_FILE"
    HASH_COUNT=1
    info "Single hash provided"
fi

FIRST_HASH=$(head -n1 "$HASH_FILE" | tr -d ' ')
info "First hash: ${FIRST_HASH:0:60}..."
echo

# ─────────────────────────────────────────────
# Hash Identification
# ─────────────────────────────────────────────
label "HASH IDENTIFICATION"

identify_hash() {
    local h="$1"
    local LEN=${#h}

    # Kerberos
    [[ "$h" == \$krb5tgs* ]]          && echo "Kerberoast (TGS-REP) → hashcat -m 13100" && return
    [[ "$h" == \$krb5asrep* ]]        && echo "AS-REP Roast → hashcat -m 18200" && return
    # NetNTLM
    [[ "$h" == *::*:*:*:* ]]          && echo "NetNTLMv2 → hashcat -m 5600" && return
    [[ "$h" =~ ^[a-fA-F0-9]{32}:[a-fA-F0-9]{32}: ]] && echo "NetNTLMv1 → hashcat -m 5500" && return
    # NTLM
    [[ "$LEN" == 32 && "$h" =~ ^[a-fA-F0-9]+$ ]] && echo "MD5 or NTLM (32 chars) → hashcat -m 0 (MD5) or -m 1000 (NTLM)" && return
    # LM:NTLM
    [[ "$h" =~ ^[a-fA-F0-9]{32}:[a-fA-F0-9]{32}$ ]] && echo "LM:NTLM → hashcat -m 1000 (use NTLM part)" && return
    # SHA1
    [[ "$LEN" == 40 && "$h" =~ ^[a-fA-F0-9]+$ ]] && echo "SHA1 → hashcat -m 100" && return
    # SHA256
    [[ "$LEN" == 64 && "$h" =~ ^[a-fA-F0-9]+$ ]] && echo "SHA256 → hashcat -m 1400" && return
    # SHA512
    [[ "$LEN" == 128 && "$h" =~ ^[a-fA-F0-9]+$ ]] && echo "SHA512 → hashcat -m 1700" && return
    # bcrypt
    [[ "$h" == \$2y* || "$h" == \$2a* || "$h" == \$2b* ]] && echo "bcrypt → hashcat -m 3200 (SLOW)" && return
    # MD5crypt
    [[ "$h" == \$1\$* ]]              && echo "MD5crypt (/etc/shadow) → hashcat -m 500" && return
    # SHA512crypt
    [[ "$h" == \$6\$* ]]              && echo "SHA512crypt (/etc/shadow) → hashcat -m 1800" && return
    # SHA256crypt
    [[ "$h" == \$5\$* ]]              && echo "SHA256crypt (/etc/shadow) → hashcat -m 7400" && return
    # MySQL
    [[ "$LEN" == 41 && "$h" =~ ^\* ]] && echo "MySQL4.1+ → hashcat -m 300" && return
    # MSSQL
    [[ "$h" == 0x0100* ]]             && echo "MSSQL 2000 → hashcat -m 131" && return
    # Apache
    [[ "$h" == \$apr1\$* ]]           && echo "Apache MD5 → hashcat -m 1600" && return
    # WordPress
    [[ "$h" == \$P\$* ]]              && echo "WordPress/phpBB MD5 → hashcat -m 400" && return
    # NTLM from secretsdump (username:rid:LM:NT:::)
    [[ "$h" == *:::* ]]               && echo "Secretsdump NTLM format → extract NT hash (4th field)" && return

    echo "Unknown — try: hash-identifier '$h' or hashid '$h'"
}

HASH_TYPE=$(identify_hash "$FIRST_HASH")
hit "Detected: $HASH_TYPE"
echo

# ─────────────────────────────────────────────
# Extract NTLM hashes from secretsdump format
# ─────────────────────────────────────────────
if grep -q ':::' "$HASH_FILE" 2>/dev/null; then
    info "Detected secretsdump format — extracting NT hashes..."
    NTLM_FILE="${HASH_FILE%.txt}_ntlm.txt"
    cut -d: -f4 "$HASH_FILE" | grep -v '^$' | grep -v 'aad3b435b51404eeaad3b435b51404ee' > "$NTLM_FILE"
    NTLM_COUNT=$(wc -l < "$NTLM_FILE")
    ok "Extracted $NTLM_COUNT NTLM hashes → $NTLM_FILE"
    HASH_FILE="$NTLM_FILE"
fi

# ─────────────────────────────────────────────
# Auto-detect hashcat mode
# ─────────────────────────────────────────────
label "AUTO CRACKING"

get_hc_mode() {
    local h="$1"
    [[ "$h" == \$krb5tgs* ]]  && echo "13100" && return
    [[ "$h" == \$krb5asrep* ]] && echo "18200" && return
    [[ "$h" == *::*:*:*:* ]]  && echo "5600"  && return
    [[ "$h" == \$6\$* ]]       && echo "1800"  && return
    [[ "$h" == \$5\$* ]]       && echo "7400"  && return
    [[ "$h" == \$1\$* ]]       && echo "500"   && return
    [[ "$h" == \$2y* || "$h" == \$2a* ]] && echo "3200" && return
    [[ "$h" == \$P\$* ]]       && echo "400"   && return
    local LEN=${#h}
    [[ "$LEN" == 32 ]] && echo "1000" && return  # assume NTLM over MD5
    [[ "$LEN" == 40 ]] && echo "100"  && return
    [[ "$LEN" == 64 ]] && echo "1400" && return
    [[ "$LEN" == 128 ]] && echo "1700" && return
    echo "0"  # default MD5
}

HC_MODE=$(get_hc_mode "$FIRST_HASH")
ok "Hashcat mode: $HC_MODE"

if [[ ! -f "$WORDLIST" ]]; then
    warn "Wordlist not found: $WORDLIST"
    warn "Trying /usr/share/wordlists/rockyou.txt..."
    WORDLIST="/usr/share/wordlists/rockyou.txt"
    [[ -f "$WORDLIST.gz" ]] && gunzip "$WORDLIST.gz" 2>/dev/null || true
fi

if [[ -f "$WORDLIST" ]]; then
    info "Running hashcat (mode $HC_MODE)..."
    echo "  hashcat -m $HC_MODE $HASH_FILE $WORDLIST --force --show 2>/dev/null"
    echo

    if command -v hashcat >/dev/null 2>&1; then
        # First try --show (already cracked)
        ALREADY=$(hashcat -m "$HC_MODE" "$HASH_FILE" --show 2>/dev/null)
        if [[ -n "$ALREADY" ]]; then
            hit "ALREADY CRACKED (from potfile):"
            echo "$ALREADY"
        fi

        # Run the crack
        hashcat -m "$HC_MODE" "$HASH_FILE" "$WORDLIST" \
            --force --quiet \
            -O 2>/dev/null && \
        {
            CRACKED=$(hashcat -m "$HC_MODE" "$HASH_FILE" --show 2>/dev/null)
            if [[ -n "$CRACKED" ]]; then
                hit "CRACKED:"
                echo "$CRACKED"
            fi
        }
    fi

    info "Also try with John:"
    echo "  john $HASH_FILE --wordlist=$WORDLIST"
    echo "  john $HASH_FILE --wordlist=$WORDLIST --rules=InsidePro"
    echo "  john --show $HASH_FILE"
else
    warn "No wordlist found. Specify path manually."
fi

# ─────────────────────────────────────────────
# Rule-based attacks
# ─────────────────────────────────────────────
label "ADVANCED CRACK STRATEGIES"

echo -e "${GREEN}[1] With rules (best-64, dive):${NC}"
echo "  hashcat -m $HC_MODE $HASH_FILE $WORDLIST -r /usr/share/hashcat/rules/best64.rule --force"
echo "  hashcat -m $HC_MODE $HASH_FILE $WORDLIST -r /usr/share/hashcat/rules/dive.rule --force"
echo
echo -e "${GREEN}[2] Mask attack (pattern-based):${NC}"
echo "  hashcat -m $HC_MODE $HASH_FILE -a 3 'Pass?d?d?d?d' --force   # Pass + 4 digits"
echo "  hashcat -m $HC_MODE $HASH_FILE -a 3 '?u?l?l?l?d?d?d!' --force  # Typical corporate"
echo
echo -e "${GREEN}[3] CombinatorAttack (two wordlists):${NC}"
echo "  hashcat -m $HC_MODE $HASH_FILE -a 1 $WORDLIST $WORDLIST --force"
echo
echo -e "${GREEN}[4] Online (if no GPU):${NC}"
echo "  https://crackstation.net  (MD5, SHA1, NTLM, LM)"
echo "  https://hashes.com/en/decrypt/hash"
echo

ok "Hash cracking helper complete."
