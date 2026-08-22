#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Cache Poisoning & Deception Tester
#
# Usage:
#   ./cache_poison_tester.sh <TARGET_URL> [OUTPUT_DIR]
#
# Examples:
#   ./cache_poison_tester.sh "http://10.10.10.10"
#   ./cache_poison_tester.sh "http://10.10.10.10/home" ./cache_out
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

TARGET_URL="${1:-}"
OUT="${2:-/tmp/cache_$(date +%s)}"

if [[ -z "$TARGET_URL" ]]; then
    echo "Usage: $0 <TARGET_URL> [OUTPUT_DIR]"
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
echo "║     WEB CACHE POISONING & DECEPTION DIAGNOSTIC          ║"
echo "║   Unkeyed Headers | Cache Keys | Reflection Probing     ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Target URL : $TARGET_URL"
echo "Output Dir : $OUT"
echo

# ─────────────────────────────────────────────
# 1. Cache Header Diagnostics
# ─────────────────────────────────────────────
label "1. CACHE IDENTIFICATION & RESPONSE HEADERS"

RESP_HEADERS=$(curl -sk -I "$TARGET_URL" 2>/dev/null)
echo "$RESP_HEADERS" | grep -iE 'X-Cache|CF-Cache-Status|Age|Cache-Control|Expires|Server|Via|X-Served-By' | tee "$OUT/cache_headers.txt"

if echo "$RESP_HEADERS" | grep -qiE 'X-Cache|CF-Cache-Status|Age:|Via:'; then
    hit "Web caching system detected in response headers!"
else
    info "No explicit cache headers detected (cache may still be present)."
fi
echo

# ─────────────────────────────────────────────
# 2. Unkeyed Header Reflection Probing
# ─────────────────────────────────────────────
label "2. UNKEYED HEADER REFLECTION & INJECTION AUDIT"

CANARY="cpent-canary-$(date +%s)"

declare -a UNKEYED_HEADERS=(
    "X-Forwarded-Host: ${CANARY}.attacker.com"
    "X-Host: ${CANARY}.attacker.com"
    "X-Forwarded-Server: ${CANARY}.attacker.com"
    "X-Original-URL: /admin"
    "X-Rewrite-URL: /admin"
    "X-Forwarded-Scheme: nothttps"
    "X-Forwarded-Proto: http"
    "Fastly-Client-IP: 127.0.0.1"
    "X-Custom-IP-Authorization: 127.0.0.1"
)

info "Injecting $((${#UNKEYED_HEADERS[@]})) unkeyed header probes..."

for h in "${UNKEYED_HEADERS[@]}"; do
    BODY=$(curl -sk -H "$h" "$TARGET_URL" 2>/dev/null)
    if echo "$BODY" | grep -q "$CANARY"; then
        hit "UNKEYED HEADER REFLECTED IN RESPONSE: $h"
        echo "  → High risk of Web Cache Poisoning via reflected header!"
        echo "  Header: $h" >> "$OUT/poison_hits.txt"
    fi
done
echo

# ─────────────────────────────────────────────
# 3. Web Cache Deception Check
# ─────────────────────────────────────────────
label "3. WEB CACHE DECEPTION PROBE"
info "Testing path extension caching (e.g. /profile.php/test.css)..."

DECEPTION_URL="${TARGET_URL%/}/test_deception.css"
DECEPTION_HEADERS=$(curl -sk -I "$DECEPTION_URL" 2>/dev/null)

if echo "$DECEPTION_HEADERS" | grep -qiE 'X-Cache: HIT|CF-Cache-Status: HIT|Age: [1-9]'; then
    hit "POSSIBLE CACHE DECEPTION! Dynamic endpoint with static extension was cached as HIT."
else
    ok "Extension appending not automatically cached."
fi
echo

label "WEB CACHE POISONING REFERENCE"
cat << 'REFEOF'
  [1] Web Cache Poisoning with X-Forwarded-Host:
    # If X-Forwarded-Host reflects in <script src="//X-Forwarded-Host/script.js">:
    # 1. Send request: GET / HTTP/1.1
    #    Host: target.com
    #    X-Forwarded-Host: attacker.com
    # 2. Cache stores attacker.com script reference
    # 3. All subsequent visitors load JS from attacker.com (Stored XSS)

  [2] Param Miner (Burp Suite Extension):
    # Automated discovery of unkeyed headers and params:
    # Right-click request -> Extensions -> Param Miner -> Guess headers
REFEOF

echo
ok "Cache diagnostic completed → $OUT"
