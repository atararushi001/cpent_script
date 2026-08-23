#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Business Logic, Session Mgmt & API Rate-Limit Tester
#
# Usage:
#   ./business_logic_tester.sh <URL> [COOKIE_HEADER] [REQUESTS_FOR_RATE_TEST]
#
# Examples:
#   ./business_logic_tester.sh "http://10.10.10.10/dashboard" "Cookie: session=abc123"
#   ./business_logic_tester.sh "http://10.10.10.10/api/login" "" 40
#
# Covers CPENT v2 blueprint Domain 3 subtopics with no prior
# dedicated tester in this toolkit:
#   - Evaluate Session Management Security
#   - Test for Business Logic Flaws in Web Applications
#   - Test APIs for Rate Limiting and Denial of Service (DoS) Attacks
#   - Test APIs for Business Logic Flaws and Session Management
#
# Session-cookie flags and rate-limit behavior are probed live;
# business-logic/workflow flaws are inherently manual, so this
# module also prints a structured manual-testing checklist.
# Authorized lab/assessment environments only.
# ============================================================

set -u

URL="${1:-}"
COOKIE_HEADER="${2:-}"
RATE_REQUESTS="${3:-30}"
OUT="/tmp/business_logic_$(date +%s)"

if [[ -z "$URL" ]]; then
    echo "Usage: $0 <URL> [COOKIE_HEADER] [REQUESTS_FOR_RATE_TEST]"
    echo "  Example: $0 'http://10.10.10.10/dashboard' 'Cookie: session=abc123'"
    echo "  Example: $0 'http://10.10.10.10/api/login' '' 40"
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
echo "║   BUSINESS LOGIC / SESSION / RATE-LIMIT TESTER           ║"
echo "║   Session Flags | Fixation | Rate-Limit | Workflow Guide  ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Target       : $URL"
echo "Cookie/Auth  : ${COOKIE_HEADER:-<none>}"
echo "Rate Reqs    : $RATE_REQUESTS"
echo "Output Dir   : $OUT"
echo

# ─────────────────────────────────────────────
# 1. Session cookie security flags
# ─────────────────────────────────────────────
label "1. SESSION COOKIE SECURITY FLAGS"

HEADERS_FILE="$OUT/response_headers.txt"
curl -sk -D "$HEADERS_FILE" -H "$COOKIE_HEADER" -o /dev/null --max-time 10 "$URL" 2>/dev/null

if grep -qi '^Set-Cookie:' "$HEADERS_FILE" 2>/dev/null; then
    grep -i '^Set-Cookie:' "$HEADERS_FILE" | while read -r line; do
        echo "  $line"
        [[ "$line" =~ [Ss]ecure ]]   || warn "    Missing 'Secure' flag -> cookie can leak over plain HTTP"
        [[ "$line" =~ [Hh]ttpOnly ]] || warn "    Missing 'HttpOnly' flag -> cookie readable via JS (XSS theft)"
        [[ "$line" =~ [Ss]ameSite ]] || warn "    Missing 'SameSite' flag -> CSRF-style cross-site request risk"
        [[ "$line" =~ [Ss]ameSite=[Nn]one ]] && warn "    SameSite=None -> confirm Secure is also set"
    done
else
    info "No Set-Cookie header observed on this request (may already"
    info "be authenticated, or app uses token-based auth - check"
    info "Authorization header handling instead)."
fi
echo

# ─────────────────────────────────────────────
# 2. Session token entropy / predictability sample
# ─────────────────────────────────────────────
label "2. SESSION TOKEN SAMPLING (entropy / predictability check)"

info "Requesting 5 fresh sessions to compare token shape..."
TOKENS_FILE="$OUT/session_samples.txt"
: > "$TOKENS_FILE"
for i in 1 2 3 4 5; do
    TOKEN=$(curl -sk -D - -o /dev/null --max-time 10 "$URL" 2>/dev/null | grep -i '^Set-Cookie:' | head -n1)
    echo "$TOKEN" >> "$TOKENS_FILE"
    sleep 1
done
cat "$TOKENS_FILE"
info "Manually inspect: fixed-length hex/base32 tokens with high"
info "entropy are expected; short, incrementing, or timestamp-based"
info "tokens indicate a predictable-session vulnerability."
echo

# ─────────────────────────────────────────────
# 3. API rate-limiting / DoS resilience probe
# ─────────────────────────────────────────────
label "3. API RATE-LIMITING & DoS RESILIENCE PROBE"

info "Firing $RATE_REQUESTS rapid sequential requests to check for"
info "missing rate-limiting (look for 429/Retry-After, or degrading"
info "response times signalling a resource-exhaustion vector)..."

RATE_LOG="$OUT/rate_limit_results.txt"
: > "$RATE_LOG"
BLOCKED=0
TOTAL_TIME_MS=0

for (( i=1; i<=RATE_REQUESTS; i++ )); do
    RESP=$(curl -sk -o /dev/null -H "$COOKIE_HEADER" --max-time 5 \
        -w "%{http_code} %{time_total}" "$URL" 2>/dev/null)
    CODE=$(echo "$RESP" | awk '{print $1}')
    TIME=$(echo "$RESP" | awk '{print $2}')
    echo "req $i -> HTTP $CODE (${TIME}s)" >> "$RATE_LOG"

    if [[ "$CODE" == "429" || "$CODE" == "503" ]]; then
        BLOCKED=1
    fi
done

if [[ "$BLOCKED" -eq 1 ]]; then
    ok "Rate limiting detected (429/503 observed) - good control."
else
    hit "No HTTP 429/503 observed across $RATE_REQUESTS rapid requests."
    hit "Candidate finding: missing/weak API rate limiting (blueprint:"
    hit "'Test APIs for Rate Limiting and Denial of Service Attacks')."
fi
LAST_TIMES=$(tail -n5 "$RATE_LOG" | awk '{print $NF}')
info "Last 5 response times: $LAST_TIMES"
echo "  Full log: $RATE_LOG"
echo

# ─────────────────────────────────────────────
# 4. HTTP verb / workflow-step tampering probe
# ─────────────────────────────────────────────
label "4. WORKFLOW-STEP / METHOD TAMPERING PROBE"

info "Testing whether this endpoint responds to unexpected verbs"
info "(a workflow-skip candidate if PUT/DELETE/PATCH succeed without"
info "the normal preceding GET/POST sequence)..."
for METHOD in GET POST PUT PATCH DELETE; do
    CODE=$(curl -sk -X "$METHOD" -H "$COOKIE_HEADER" --max-time 5 \
        -o /dev/null -w "%{http_code}" "$URL" 2>/dev/null)
    if [[ "$CODE" =~ ^(200|201|204)$ ]]; then
        hit "Method $METHOD -> HTTP $CODE (endpoint accepted an unexpected verb)"
    else
        info "Method $METHOD -> HTTP $CODE"
    fi
done
echo

# ─────────────────────────────────────────────
# 5. Manual business-logic testing checklist
#    (inherently contextual - cannot be automated generically)
# ─────────────────────────────────────────────
label "5. MANUAL BUSINESS LOGIC TESTING CHECKLIST"

cat <<'CHECKLIST'
  Workflow / Sequencing:
    [ ] Can a later step in a multi-step flow be called directly,
        skipping earlier mandatory steps (e.g. skip payment, go
        straight to order-confirmation endpoint)?
    [ ] Can a completed workflow be replayed (resubmit a paid order,
        reuse a one-time coupon/token twice)?
    [ ] Does the server re-validate state server-side, or trust a
        client-supplied "step" or "status" parameter?

  Parameter / Value Abuse:
    [ ] Negative or zero quantities/amounts (qty=-1, price=0.01)
    [ ] Integer overflow on quantity/price fields
    [ ] Currency/unit confusion (submit in a different currency than
        displayed, check for missing server-side conversion)
    [ ] Coupon/discount stacking beyond intended limits

  Race Conditions:
    [ ] Fire the same request N times in parallel (redeem coupon,
        withdraw funds, like/vote) - check for TOCTOU double-spend:
          for i in $(seq 1 10); do curl -s <URL> & done; wait
    [ ] Concurrent password-reset / MFA-code requests

  Privilege & Session Boundaries:
    [ ] Does logout actually invalidate the session server-side, or
        does the old token keep working (test with saved cookie)?
    [ ] Are concurrent sessions from two devices both allowed when
        the app implies single-session-only?
    [ ] Password change/reset: does it invalidate other active
        sessions and refresh tokens?

  Trust Boundary / Client-Side Enforcement:
    [ ] Are business rules (max discount, role checks, price limits)
        enforced only in JS/mobile client and trivially bypassed by
        replaying the request directly with curl/Burp Repeater?
CHECKLIST

echo
label "SUMMARY"
echo "Target        : $URL"
echo "Rate-limit    : $([[ $BLOCKED -eq 1 ]] && echo 'ENFORCED' || echo 'NOT OBSERVED - investigate further')"
echo "Output Dir    : $OUT"
ok "Business logic / session / rate-limit assessment completed."
