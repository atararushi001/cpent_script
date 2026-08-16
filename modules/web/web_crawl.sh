#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Crawler / Endpoint Discovery
#
# Usage:
#   ./web_crawl.sh <TARGET> <TARGET_DIRECTORY>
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

WEB_DIR="$TARGET_DIR/web/07_crawl"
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
echo "                 WEB CRAWL / ENDPOINT DISCOVERY"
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

# ------------------------------------------------------------
# Katana crawl
# ------------------------------------------------------------

if command -v katana >/dev/null 2>&1; then

    log "Running Katana endpoint discovery..."

    : > "$WEB_DIR/katana_urls.txt"

    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue

        katana \
            -u "$URL" \
            -silent \
            -depth 3 \
            -jc \
            -kf all \
            -timeout 8 \
            -c 10 \
            >> "$WEB_DIR/katana_urls.txt" 2>/dev/null || true

    done < "$URLS"

    sort -u "$WEB_DIR/katana_urls.txt" -o "$WEB_DIR/katana_urls.txt"

    ok "Katana results saved."

else
    warn "Katana is not installed."
fi

# ------------------------------------------------------------
# Basic curl crawler fallback
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Collecting links from root pages..."

    : > "$WEB_DIR/root_pages.txt"
    : > "$WEB_DIR/extracted_links.txt"

    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue

        BODY="/tmp/cpent_crawl_body_$$"

        curl \
            -k \
            -sS \
            -L \
            --max-time 8 \
            "$URL" \
            -o "$BODY" 2>/dev/null || true

        if [[ -s "$BODY" ]]; then
            echo "============================================================" >> "$WEB_DIR/root_pages.txt"
            echo "URL: $URL" >> "$WEB_DIR/root_pages.txt"
            echo "============================================================" >> "$WEB_DIR/root_pages.txt"

            grep -Eio \
                'href=["'\''][^"'\'']+|src=["'\''][^"'\'']+|action=["'\''][^"'\'']+' \
                "$BODY" |
                sed -E 's/^(href|src|action)=["'\'']//I' |
                sed 's/["'\'']$//' |
                sort -u >> "$WEB_DIR/extracted_links.txt"
        fi

        rm -f "$BODY"

    done < "$URLS"

    sort -u "$WEB_DIR/extracted_links.txt" -o "$WEB_DIR/extracted_links.txt"

    ok "Root-page link extraction saved."

else
    warn "curl is not installed."
fi

# ------------------------------------------------------------
# Extract endpoint classes
# ------------------------------------------------------------

log "Classifying discovered endpoints..."

ENDPOINTS="$WEB_DIR/interesting_endpoints.txt"

{
    echo "============================================================"
    echo "INTERESTING WEB ENDPOINTS"
    echo "============================================================"

    grep -Ehi \
        '(/api(/|$)|/api/v[0-9]+|/graphql|/swagger|/openapi|/admin|/login|/signin|/logout|/register|/signup|/upload|/download|/file|/files|/debug|/test|/dev|/internal|/health|/status|/metrics|/actuator|/console|/config|[?&](id|uid|user|file|path|url|uri|redirect|next|return|callback|query|search|page|cmd|exec)=)' \
        "$WEB_DIR"/*.txt \
        2>/dev/null |
        sort -u |
        head -n 1000 || true

} > "$ENDPOINTS"

# ------------------------------------------------------------
# Extract parameters
# ------------------------------------------------------------

PARAMS="$WEB_DIR/parameters.txt"

{
    grep -Eho \
        '[?&][A-Za-z0-9_.-]+=' \
        "$WEB_DIR"/*.txt \
        2>/dev/null |
        sed 's/^[?&]//' |
        sed 's/=$//' |
        sort -fu
} > "$PARAMS"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_CRAWL_SUMMARY.txt"

{
    echo "============================================================"
    echo "             WEB CRAWL / ENDPOINT SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Interesting endpoints:"
    cat "$ENDPOINTS" 2>/dev/null || true

    echo
    echo "Observed parameters:"
    cat "$PARAMS" 2>/dev/null || true

    echo
    echo "Total Katana URLs:"
    if [[ -f "$WEB_DIR/katana_urls.txt" ]]; then
        wc -l < "$WEB_DIR/katana_urls.txt"
    else
        echo "0"
    fi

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

ok "Web crawl completed."
ok "Results saved to: $WEB_DIR"

echo