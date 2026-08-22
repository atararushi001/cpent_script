#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - IDOR & BOLA Assessment Helper
#
# Usage:
#   ./idor_tester.sh <URL_WITH_ID_OR_FUZZ> [START_ID] [END_ID] [COOKIE/HEADER]
#
# Examples:
#   ./idor_tester.sh "http://10.10.10.10/api/user/FUZZ" 1 50
#   ./idor_tester.sh "http://10.10.10.10/profile.php?id=FUZZ" 100 130 "Cookie: session=xyz"
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

URL_TEMPLATE="${1:-}"
START_ID="${2:-1}"
END_ID="${3:-30}"
HEADER_AUTH="${4:-}"
OUT="/tmp/idor_$(date +%s)"

if [[ -z "$URL_TEMPLATE" ]]; then
    echo "Usage: $0 <URL_WITH_FUZZ> [START_ID] [END_ID] [HEADER_OR_COOKIE]"
    echo "  Example: $0 'http://10.10.10.10/api/users/FUZZ' 1 50"
    echo "  Example: $0 'http://10.10.10.10/order?id=FUZZ' 1000 1020 'Cookie: token=abc'"
    exit 1
fi

mkdir -p "$OUT"

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }
hit()  { echo -e "${RED}[!!!]${NC} $1"; }
label(){ echo -e "\n${CYAN}━━━ $1 ━━━${NC}"; }

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║          IDOR & BOLA ASSESSMENT TESTER                  ║"
echo "║   Sequential Fuzzing | Differential Sizing | Tampering   ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Target Pattern : $URL_TEMPLATE"
echo "Range          : $START_ID to $END_ID"
echo "Header Auth    : ${HEADER_AUTH:-<none>}"
echo "Output Dir     : $OUT"
echo

# Baseline size probe (using nonexistent ID to find reject size)
info "Establishing baseline response with invalid probe..."
PROBE_URL="${URL_TEMPLATE//FUZZ/999999999}"
BASELINE_SIZE=$(curl -sk -H "$HEADER_AUTH" --max-time 5 -o /dev/null -w "%{size_download}" "$PROBE_URL" 2>/dev/null || echo 0)
info "Baseline error/missing response size: $BASELINE_SIZE bytes"
echo

RESULTS_FILE="$OUT/idor_findings.txt"
printf "%-10s %-12s %-10s %s\n" "ID" "HTTP STATUS" "SIZE (B)" "PREVIEW / DATA" | tee "$RESULTS_FILE"
echo "─────────────────────────────────────────────────────────────" | tee -a "$RESULTS_FILE"

HIT_COUNT=0

for (( id=START_ID; id<=END_ID; id++ )); do
    TEST_URL="${URL_TEMPLATE//FUZZ/$id}"
    
    RESP=$(curl -sk -H "$HEADER_AUTH" --max-time 5 -w "\n###STATUS###%{http_code}###SIZE###%{size_download}" "$TEST_URL" 2>/dev/null)
    
    HTTP_CODE=$(echo "$RESP" | grep "###STATUS###" | grep -oP '###STATUS###\K[0-9]+')
    SIZE=$(echo "$RESP" | grep -oP '###SIZE###\K[0-9]+')
    BODY=$(echo "$RESP" | grep -v "###STATUS###")
    
    # Filter non-responses
    [[ -z "$HTTP_CODE" ]] && continue

    # Check if this looks like valid accessible data
    if [[ "$HTTP_CODE" == "200" && "$SIZE" != "$BASELINE_SIZE" && "$SIZE" -gt 0 ]]; then
        PREVIEW=$(echo "$BODY" | tr -d '\r\n' | head -c 50)
        printf "${GREEN}%-10s %-12s %-10s %s...${NC}\n" "$id" "HTTP $HTTP_CODE" "$SIZE" "$PREVIEW"
        printf "%-10s %-12s %-10s %s\n" "$id" "HTTP $HTTP_CODE" "$SIZE" "$PREVIEW" >> "$RESULTS_FILE"
        HIT_COUNT=$((HIT_COUNT + 1))
        
        # Save individual response
        echo "$BODY" > "$OUT/response_id_${id}.txt"
    else
        printf "\r[*] Testing ID %d / %d (Valid hits: %d)" "$id" "$END_ID" "$HIT_COUNT"
    fi
done
echo
echo

label "HTTP METHOD TAMPERING ASSESSMENT"
info "Testing HTTP verb tampering on ID $START_ID..."

for METHOD in GET POST PUT PATCH DELETE OPTIONS HEAD; do
    METHOD_URL="${URL_TEMPLATE//FUZZ/$START_ID}"
    M_CODE=$(curl -sk -X "$METHOD" -H "$HEADER_AUTH" --max-time 5 -o /dev/null -w "%{http_code}" "$METHOD_URL" 2>/dev/null)
    if [[ "$M_CODE" =~ ^(200|201|204|405)$ ]]; then
        ok "Method $METHOD → HTTP $M_CODE"
    fi
done
echo

label "IDOR ASSESSMENT SUMMARY"
echo "Target Pattern : $URL_TEMPLATE"
echo "Total Probed   : $((END_ID - START_ID + 1))"
echo "Accessible IDs : $HIT_COUNT"
echo "Log File       : $RESULTS_FILE"

ok "IDOR assessment completed."
