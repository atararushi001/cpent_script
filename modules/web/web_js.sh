#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - JavaScript Discovery / Endpoint Analysis
#
# Usage:
#   ./web_js.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Discovery only - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/08_javascript"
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
echo "              JAVASCRIPT DISCOVERY / ANALYSIS"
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

JS_URLS="$WEB_DIR/javascript_urls.txt"
: > "$JS_URLS"

# ------------------------------------------------------------
# Collect JavaScript URLs from crawler output
# ------------------------------------------------------------

log "Collecting JavaScript URLs from crawler results..."

for FILE in \
    "$TARGET_DIR/web/07_crawl/katana_urls.txt" \
    "$TARGET_DIR/web/07_crawl/extracted_links.txt"
do
    [[ -f "$FILE" ]] || continue

    grep -Eio \
        'https?://[^[:space:]"<>]+\.js([?][^[:space:]"<>]*)?' \
        "$FILE" 2>/dev/null || true
done |
sed 's/[),;]$//' |
sort -u > "$JS_URLS"

# ------------------------------------------------------------
# Collect script references directly from root pages
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Extracting script references from web pages..."

    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue

        curl \
            -k \
            -sS \
            -L \
            --max-time 8 \
            "$URL" 2>/dev/null |
        grep -Eio \
            '<script[^>]+src=["'\''][^"'\'']+\.js([^"'\'']*)?["'\'']' |
        sed -E 's/.*src=["'\'']([^"'\'']+)["'\''].*/\1/I' |
        while IFS= read -r JS; do
            [[ -z "$JS" ]] && continue

            case "$JS" in
                http://*|https://*)
                    echo "$JS"
                    ;;
                /*)
                    SCHEME="$(printf '%s' "$URL" | sed -E 's#^(https?://[^/]+).*#\1#')"
                    echo "$SCHEME$JS"
                    ;;
                *)
                    BASE="${URL%/*}"
                    echo "$BASE/$JS"
                    ;;
            esac
        done

    done < "$URLS" >> "$JS_URLS"

    sort -u "$JS_URLS" -o "$JS_URLS"

    ok "JavaScript URL list saved."

else
    warn "curl is not installed."
fi

# ------------------------------------------------------------
# Download JavaScript for local string analysis
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1 && [[ -s "$JS_URLS" ]]; then

    log "Downloading JavaScript for local analysis..."

    mkdir -p "$WEB_DIR/js"

    COUNT=0

    while IFS= read -r JSURL; do
        [[ -z "$JSURL" ]] && continue

        COUNT=$((COUNT + 1))

        # Keep the collection bounded for exam efficiency.
        if [[ "$COUNT" -gt 100 ]]; then
            break
        fi

        NAME="$(printf '%s' "$JSURL" | sha256sum | awk '{print $1}').js"

        curl \
            -k \
            -sS \
            -L \
            --max-time 10 \
            --max-filesize 5242880 \
            "$JSURL" \
            -o "$WEB_DIR/js/$NAME" 2>/dev/null || rm -f "$WEB_DIR/js/$NAME"

    done < "$JS_URLS"

    ok "Downloaded JavaScript files: $(find "$WEB_DIR/js" -type f 2>/dev/null | wc -l)"

else
    warn "No JavaScript URLs available."
fi

# ------------------------------------------------------------
# Extract endpoints and technology indicators
# ------------------------------------------------------------

log "Analyzing JavaScript strings..."

ENDPOINTS="$WEB_DIR/js_endpoints.txt"

{
    grep -RhoE \
        'https?://[^"'\''[:space:]<>]+|/api/[A-Za-z0-9_./?=&${}-]+|/graphql[^"'\''[:space:]<>]*|/swagger[^"'\''[:space:]<>]*|/openapi[^"'\''[:space:]<>]*|/[A-Za-z0-9_-]+/[A-Za-z0-9_./?-]*(login|auth|admin|upload|download|users?|accounts?|internal|debug|config)[A-Za-z0-9_./?=&${}-]*' \
        "$WEB_DIR/js" \
        2>/dev/null |
        sed 's/[),;]$//' |
        sort -u |
        head -n 2000 || true

} > "$ENDPOINTS"

TECH="$WEB_DIR/js_technology.txt"

{
    grep -RhoEi \
        'React|ReactDOM|Angular|Vue|Nuxt|Next\.js|jQuery|Axios|Webpack|Vite|Svelte|Bootstrap|Lodash|Moment|Express|GraphQL|Apollo|Socket\.IO' \
        "$WEB_DIR/js" \
        2>/dev/null |
        sort -fu |
        head -n 300 || true

} > "$TECH"

# ------------------------------------------------------------
# Potential secret indicators
# ------------------------------------------------------------

log "Checking for potential secret indicators without printing values..."

SECRET="$WEB_DIR/secret_indicators.txt"

{
    echo "Potential secret-like indicators found in JavaScript:"
    echo

    grep -RniE \
        'api[_-]?key|access[_-]?token|secret[_-]?key|client[_-]?secret|authorization|bearer[[:space:]]|private[_-]?key|password[[:space:]]*[:=]|AWS_ACCESS_KEY_ID|AIza[0-9A-Za-z_-]{20,}|github_pat_' \
        "$WEB_DIR/js" \
        2>/dev/null |
        sed -E 's/([=:][[:space:]]*)[^[:space:]"'\'']+/\1[REDACTED]/' |
        head -n 300 || true

} > "$SECRET"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_JS_SUMMARY.txt"

{
    echo "============================================================"
    echo "             JAVASCRIPT ANALYSIS SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "JavaScript URLs:"
    cat "$JS_URLS" 2>/dev/null || true

    echo
    echo "Potential endpoints:"
    cat "$ENDPOINTS" 2>/dev/null || true

    echo
    echo "Technology indicators:"
    cat "$TECH" 2>/dev/null || true

    echo
    echo "Potential secret indicators:"
    cat "$SECRET" 2>/dev/null || true

    echo
    echo "IMPORTANT:"
    echo "Secret-like matches are indicators only. Values are redacted."
    echo "Validate findings manually and handle any real secrets securely."
    echo
    echo "Collected files:"
    find "$WEB_DIR" \
        -maxdepth 2 \
        -type f \
        -printf '%P\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "JavaScript discovery/analysis completed."
ok "Results saved to: $WEB_DIR"

echo