#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - CORS Configuration Assessment
#
# Usage:
#   ./web_cors.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Read-only CORS assessment - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/11_cors"
mkdir -p "$WEB_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "                    CORS ASSESSMENT"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

URLS="$TARGET_DIR/web/01_discovery/url_candidates.txt"

if [[ ! -s "$URLS" ]]; then
    URLS="$WEB_DIR/url_candidates.txt"
    cat > "$URLS" <<EOF
http://$TARGET/
https://$TARGET/
http://$TARGET:8000/
http://$TARGET:8080/
https://$TARGET:8443/
EOF
    warn "No discovery URL list found; using common URLs."
fi

if ! command -v curl >/dev/null 2>&1; then
    warn "curl is not installed."
    exit 1
fi

RESULTS="$WEB_DIR/cors_results.txt"
: > "$RESULTS"

# Use a clearly external-looking origin for configuration testing.
TEST_ORIGIN="https://cors-test.invalid"

log "Checking CORS response headers..."

while IFS= read -r URL; do
    [[ -z "$URL" ]] && continue

    {
        echo "============================================================"
        echo "URL: $URL"
        echo "Test Origin: $TEST_ORIGIN"
        echo "============================================================"

        curl \
            -k \
            -sS \
            -D - \
            -o /dev/null \
            -H "Origin: $TEST_ORIGIN" \
            --max-time 8 \
            "$URL" 2>/dev/null |
            tr -d '\r' |
            grep -Ei \
                '^HTTP/|^access-control-|^vary:|^server:|^content-type:' || true

        echo

    } >> "$RESULTS"

done < "$URLS"

ok "CORS response results saved."

# ------------------------------------------------------------
# OPTIONS / preflight metadata
# ------------------------------------------------------------

log "Checking CORS preflight behavior..."

PREFLIGHT="$WEB_DIR/cors_preflight.txt"
: > "$PREFLIGHT"

while IFS= read -r URL; do
    [[ -z "$URL" ]] && continue

    {
        echo "============================================================"
        echo "URL: $URL"
        echo "============================================================"

        curl \
            -k \
            -sS \
            -X OPTIONS \
            -D - \
            -o /dev/null \
            -H "Origin: $TEST_ORIGIN" \
            -H "Access-Control-Request-Method: GET" \
            -H "Access-Control-Request-Headers: authorization,content-type" \
            --max-time 8 \
            "$URL" 2>/dev/null |
            tr -d '\r' |
            grep -Ei \
                '^HTTP/|^allow:|^access-control-|^vary:' || true

        echo

    } >> "$PREFLIGHT"

done < "$URLS"

# ------------------------------------------------------------
# Analyze potentially risky combinations
# ------------------------------------------------------------

log "Analyzing CORS configuration..."

ANALYSIS="$WEB_DIR/cors_analysis.txt"

{
    echo "============================================================"
    echo "CORS CONFIGURATION ANALYSIS"
    echo "============================================================"
    echo

    echo "[Observed Origins]"
    grep -Ei '^access-control-allow-origin:' "$RESULTS" |
        sort -fu |
        head -n 100 || true

    echo
    echo "[Credentials]"
    grep -Ei '^access-control-allow-credentials:' "$RESULTS" |
        sort -fu |
        head -n 100 || true

    echo
    echo "[Allowed Methods]"
    grep -Ei '^access-control-allow-methods:' "$RESULTS" "$PREFLIGHT" |
        sort -fu |
        head -n 100 || true

    echo
    echo "[Allowed Headers]"
    grep -Ei '^access-control-allow-headers:' "$RESULTS" "$PREFLIGHT" |
        sort -fu |
        head -n 100 || true

    echo
    echo "[Potentially Interesting Combinations]"
    if grep -Eqi '^access-control-allow-origin:[[:space:]]*https://cors-test\.invalid' "$RESULTS" &&
       grep -Eqi '^access-control-allow-credentials:[[:space:]]*true' "$RESULTS"; then
        echo "The test Origin was reflected/allowed together with credentials."
        echo "Manually validate whether this is exploitable in the application's context."
    else
        echo "No direct test-origin + credential combination observed."
    fi

    if grep -Eqi '^access-control-allow-origin:[[:space:]]*\*' "$RESULTS"; then
        echo "Wildcard Access-Control-Allow-Origin observed."
        echo "Determine whether sensitive authenticated responses are affected."
    fi

} > "$ANALYSIS"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_CORS_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  CORS ASSESSMENT SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    cat "$ANALYSIS"
    echo
    echo "IMPORTANT:"
    echo "CORS behavior depends on the affected endpoint and whether"
    echo "credentials/sensitive responses are actually accessible."
    echo "A wildcard or permissive header alone is not automatically"
    echo "a vulnerability."
    echo
    echo "Collected files:"
    find "$WEB_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort
    echo
    echo "============================================================"

} > "$SUMMARY"

ok "CORS assessment completed."
ok "Results saved to: $WEB_DIR"

echo