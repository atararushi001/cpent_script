#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Security Headers / HTTP Configuration
#
# Usage:
#   ./web_headers.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Read-only configuration assessment - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/10_headers"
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
echo "             WEB HEADERS / HTTP CONFIGURATION"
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

# ------------------------------------------------------------
# Collect headers
# ------------------------------------------------------------

log "Collecting HTTP response headers..."

HEADERS="$WEB_DIR/headers.txt"
: > "$HEADERS"

while IFS= read -r URL; do
    [[ -z "$URL" ]] && continue

    {
        echo "============================================================"
        echo "URL: $URL"
        echo "============================================================"

        curl \
            -k \
            -sS \
            -L \
            --max-redirs 3 \
            --max-time 8 \
            -D - \
            -o /dev/null \
            "$URL" 2>/dev/null |
            tr -d '\r'

        echo

    } >> "$HEADERS"

done < "$URLS"

ok "Headers collected."

# ------------------------------------------------------------
# Analyze important security headers
# ------------------------------------------------------------

log "Analyzing security headers..."

SECURITY="$WEB_DIR/security_header_analysis.txt"

{
    echo "============================================================"
    echo "SECURITY HEADER ANALYSIS"
    echo "============================================================"
    echo

    for HEADER in \
        "strict-transport-security" \
        "content-security-policy" \
        "x-content-type-options" \
        "x-frame-options" \
        "referrer-policy" \
        "permissions-policy" \
        "cross-origin-opener-policy" \
        "cross-origin-resource-policy"
    do
        echo "[$HEADER]"

        if grep -Eqi "^$HEADER:" "$HEADERS"; then
            grep -Ei "^$HEADER:" "$HEADERS" | sort -fu | head -n 20
        else
            echo "Not observed."
        fi

        echo
    done

} > "$SECURITY"

# ------------------------------------------------------------
# Information disclosure headers
# ------------------------------------------------------------

log "Checking information-disclosure headers..."

DISCLOSURE="$WEB_DIR/information_disclosure.txt"

{
    echo "============================================================"
    echo "INFORMATION DISCLOSURE HEADERS"
    echo "============================================================"

    grep -Ei \
        '^server:|^x-powered-by:|^x-generator:|^x-aspnet|^x-runtime:|^via:|^x-debug|^x-version:' \
        "$HEADERS" |
        sort -fu |
        head -n 200 || true

} > "$DISCLOSURE"

# ------------------------------------------------------------
# Cookie attributes
# ------------------------------------------------------------

log "Analyzing Set-Cookie attributes..."

COOKIES="$WEB_DIR/cookie_analysis.txt"

{
    echo "============================================================"
    echo "COOKIE SECURITY ANALYSIS"
    echo "============================================================"

    grep -Ei '^set-cookie:' "$HEADERS" |
    while IFS= read -r LINE; do
        COOKIE_NAME="$(printf '%s' "$LINE" | sed -E 's/^set-cookie:[[:space:]]*([^=;]+).*/\1/I')"

        HAS_SECURE="NO"
        HAS_HTTPONLY="NO"
        HAS_SAMESITE="NO"

        printf '%s' "$LINE" | grep -Eqi ';[[:space:]]*secure([;[:space:]]|$)' && HAS_SECURE="YES"
        printf '%s' "$LINE" | grep -Eqi ';[[:space:]]*httponly([;[:space:]]|$)' && HAS_HTTPONLY="YES"
        printf '%s' "$LINE" | grep -Eqi ';[[:space:]]*samesite[[:space:]]*=' && HAS_SAMESITE="YES"

        echo "Cookie: $COOKIE_NAME | Secure=$HAS_SECURE | HttpOnly=$HAS_HTTPONLY | SameSite=$HAS_SAMESITE"
    done

} > "$COOKIES"

# ------------------------------------------------------------
# HTTP methods
# ------------------------------------------------------------

log "Checking advertised HTTP methods..."

METHODS="$WEB_DIR/http_methods.txt"

{
    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue

        echo "============================================================"
        echo "URL: $URL"
        echo "============================================================"

        curl \
            -k \
            -sS \
            -X OPTIONS \
            -D - \
            -o /dev/null \
            --max-time 8 \
            "$URL" 2>/dev/null |
            tr -d '\r' |
            grep -Ei '^HTTP/|^allow:|^access-control-allow-methods:' || true

        echo

    done < "$URLS"

} > "$METHODS"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_HEADERS_SUMMARY.txt"

{
    echo "============================================================"
    echo "          WEB HEADERS / HTTP CONFIGURATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Security headers:"
    cat "$SECURITY"

    echo
    echo "Information disclosure:"
    cat "$DISCLOSURE"

    echo
    echo "Cookies:"
    cat "$COOKIES"

    echo
    echo "HTTP methods:"
    cat "$METHODS"

    echo
    echo "IMPORTANT:"
    echo "A missing header is not automatically a vulnerability."
    echo "Validate risk in the application's actual context."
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

ok "Web header/configuration assessment completed."
ok "Results saved to: $WEB_DIR"

echo