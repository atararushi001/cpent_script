#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Authentication / Session Surface Audit
#
# Usage:
#   ./web_auth_audit.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Read-only discovery/configuration assessment.
# No credential guessing, spraying, or brute forcing.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/12_authentication"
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
echo "          WEB AUTHENTICATION / SESSION SURFACE AUDIT"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

URLS="$TARGET_DIR/web/01_discovery/url_candidates.txt"
CRAWL="$TARGET_DIR/web/07_crawl"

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
# Authentication endpoint discovery
# ------------------------------------------------------------

log "Finding authentication-related endpoints..."

AUTH_URLS="$WEB_DIR/authentication_urls.txt"

{
    grep -RhoE \
        'https?://[^[:space:]"<>]+|/[A-Za-z0-9_./?=&${}-]+' \
        "$CRAWL" \
        "$TARGET_DIR/web/08_javascript" \
        2>/dev/null |
        grep -Ei \
        'login|signin|sign-in|logout|signout|sign-out|register|signup|sign-up|forgot|reset|password|account|profile|session|oauth|authorize|token|auth' |
        sort -u || true
} > "$AUTH_URLS"

# Also test common authentication paths.
while IFS= read -r BASE; do
    [[ -z "$BASE" ]] && continue
    BASE="${BASE%/}"

    for PATHNAME in \
        "login" "signin" "sign-in" "logout" "register" "signup" \
        "forgot-password" "reset-password" "password/reset" \
        "account" "profile" "auth" "oauth" "authorize" "token"
    do
        echo "$BASE/$PATHNAME"
    done
done < "$URLS" >> "$AUTH_URLS"

sort -u "$AUTH_URLS" -o "$AUTH_URLS"

ok "Authentication URL candidates saved."

# ------------------------------------------------------------
# Probe authentication endpoints
# ------------------------------------------------------------

log "Checking authentication endpoint behavior..."

PROBE="$WEB_DIR/authentication_probe.txt"
: > "$PROBE"

while IFS= read -r URL; do
    [[ -z "$URL" ]] && continue

    RESPONSE="$(
        curl \
            -k \
            -sS \
            -I \
            -L \
            --max-redirs 3 \
            --max-time 8 \
            "$URL" 2>/dev/null |
        tr -d '\r' |
        grep -Ei \
            '^HTTP/|^location:|^www-authenticate:|^set-cookie:|^content-type:|^content-length:' |
        head -n 20
    )" || true

    STATUS="$(printf '%s\n' "$RESPONSE" | grep -E '^HTTP/' | tail -n 1 | awk '{print $2}')"

    case "$STATUS" in
        200|204|301|302|307|308|401|403|405)
            {
                echo "URL: $URL"
                echo "$RESPONSE"
                echo
            } >> "$PROBE"
            ;;
    esac

done < "$AUTH_URLS"

# ------------------------------------------------------------
# Authentication schemes
# ------------------------------------------------------------

log "Identifying authentication schemes..."

SCHEMES="$WEB_DIR/authentication_schemes.txt"

{
    echo "Observed authentication-related headers:"
    grep -Ei \
        '^www-authenticate:|^authorization:|^location:.*(oauth|authorize|login|signin)|^set-cookie:' \
        "$PROBE" |
        head -n 300 || true

} > "$SCHEMES"

# ------------------------------------------------------------
# Session cookie analysis
# ------------------------------------------------------------

log "Analyzing session-cookie attributes..."

COOKIES="$WEB_DIR/session_cookie_analysis.txt"

{
    echo "============================================================"
    echo "SESSION COOKIE ANALYSIS"
    echo "============================================================"

    grep -Ei '^set-cookie:' "$PROBE" |
    while IFS= read -r LINE; do
        NAME="$(printf '%s' "$LINE" | sed -E 's/^set-cookie:[[:space:]]*([^=;]+).*/\1/I')"

        SECURE="NO"
        HTTPONLY="NO"
        SAMESITE="NO"

        printf '%s' "$LINE" | grep -Eqi ';[[:space:]]*secure([;[:space:]]|$)' && SECURE="YES"
        printf '%s' "$LINE" | grep -Eqi ';[[:space:]]*httponly([;[:space:]]|$)' && HTTPONLY="YES"
        printf '%s' "$LINE" | grep -Eqi ';[[:space:]]*samesite[[:space:]]*=' && SAMESITE="YES"

        echo "Cookie: $NAME | Secure=$SECURE | HttpOnly=$HTTPONLY | SameSite=$SAMESITE"
    done

} > "$COOKIES"

# ------------------------------------------------------------
# Login-form indicators
# ------------------------------------------------------------

log "Checking pages for login-form indicators..."

FORMS="$WEB_DIR/login_form_indicators.txt"
: > "$FORMS"

while IFS= read -r URL; do
    [[ -z "$URL" ]] && continue

    BODY="$(mktemp)"

    if curl \
        -k \
        -sS \
        -L \
        --max-time 8 \
        "$URL" \
        -o "$BODY" 2>/dev/null; then

        if grep -Eqi \
            '<input[^>]+type=["'\'']password|<form[^>]+(login|signin|auth)|name=["'\''](password|passwd|username|email)' \
            "$BODY"; then

            echo "Potential login form: $URL" >> "$FORMS"
        fi
    fi

    rm -f "$BODY"

done < "$URLS"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_AUTH_SUMMARY.txt"

{
    echo "============================================================"
    echo "          WEB AUTHENTICATION / SESSION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Authentication URL candidates:"
    cat "$AUTH_URLS"

    echo
    echo "Authentication probes:"
    cat "$PROBE"

    echo
    echo "Authentication schemes:"
    cat "$SCHEMES"

    echo
    echo "Session cookies:"
    cat "$COOKIES"

    echo
    echo "Login-form indicators:"
    cat "$FORMS"

    echo
    echo "IMPORTANT:"
    echo "This module does not attempt credentials. Findings require"
    echo "manual validation of authentication and authorization logic."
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

ok "Web authentication/session audit completed."
ok "Results saved to: $WEB_DIR"

echo