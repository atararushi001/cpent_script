#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web API / GraphQL / OpenAPI Discovery
#
# Usage:
#   ./web_api.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Discovery and read-only metadata checks only.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/09_api"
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
echo "                WEB API / GRAPHQL DISCOVERY"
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
# Common API/documentation endpoints
# ------------------------------------------------------------

ENDPOINTS=(
    "api"
    "api/v1"
    "api/v2"
    "api/v3"
    "api/docs"
    "api-docs"
    "docs"
    "swagger"
    "swagger/"
    "swagger-ui"
    "swagger-ui/"
    "swagger.json"
    "swagger.yaml"
    "openapi.json"
    "openapi.yaml"
    "openapi"
    "graphql"
    "graphiql"
    "playground"
    ".well-known/openid-configuration"
)

if ! command -v curl >/dev/null 2>&1; then
    warn "curl is not installed."
    exit 1
fi

log "Checking common API/documentation endpoints..."

API_PROBE="$WEB_DIR/api_probe.txt"
: > "$API_PROBE"

while IFS= read -r BASE; do
    [[ -z "$BASE" ]] && continue
    BASE="${BASE%/}"

    for PATHNAME in "${ENDPOINTS[@]}"; do
        URL="$BASE/$PATHNAME"

        RESPONSE="$(
            curl \
                -k \
                -sS \
                -I \
                -L \
                --max-redirs 2 \
                --max-time 6 \
                "$URL" 2>/dev/null |
            tr -d '\r' |
            grep -Ei '^HTTP/|^content-type:|^content-length:|^location:|^server:' |
            head -n 10
        )" || true

        STATUS="$(printf '%s\n' "$RESPONSE" | grep -E '^HTTP/' | tail -n 1 | awk '{print $2}')"

        case "$STATUS" in
            200|204|301|302|307|308|401|403|405)
                {
                    echo "URL: $URL"
                    echo "$RESPONSE"
                    echo
                } >> "$API_PROBE"
                ;;
        esac
    done

done < "$URLS"

ok "API endpoint probe saved."

# ------------------------------------------------------------
# Pull API candidates from crawler/JS results
# ------------------------------------------------------------

log "Collecting API candidates from previous modules..."

API_CANDIDATES="$WEB_DIR/api_candidates.txt"

{
    grep -RhiE \
        'https?://[^[:space:]"<>]+/(api|graphql|swagger|openapi)[^[:space:]"<>]*|/(api|graphql|swagger|openapi)(/|[?]|$)' \
        "$TARGET_DIR/web/07_crawl" \
        "$TARGET_DIR/web/08_javascript" \
        2>/dev/null || true
} |
sed 's/[),;]$//' |
sort -u |
head -n 2000 > "$API_CANDIDATES"

# ------------------------------------------------------------
# Fetch documentation metadata where discovered
# ------------------------------------------------------------

log "Collecting OpenAPI/Swagger metadata..."

DOCS="$WEB_DIR/api_documentation.txt"
: > "$DOCS"

while IFS= read -r BASE; do
    [[ -z "$BASE" ]] && continue
    BASE="${BASE%/}"

    for PATHNAME in \
        "swagger.json" \
        "swagger.yaml" \
        "openapi.json" \
        "openapi.yaml" \
        "api/openapi.json" \
        "api/swagger.json"
    do
        URL="$BASE/$PATHNAME"

        {
            echo "============================================================"
            echo "URL: $URL"
            echo "============================================================"

            curl \
                -k \
                -sS \
                --max-time 8 \
                "$URL" 2>/dev/null |
            head -c 1048576 || true

            echo
        } >> "$DOCS"

    done

done < "$URLS"

# ------------------------------------------------------------
# Extract API methods/paths from documentation
# ------------------------------------------------------------

log "Extracting API paths and methods..."

API_PATHS="$WEB_DIR/api_paths.txt"

{
    grep -Eho \
        '["'\'']/(api|graphql|v[0-9]+|users?|accounts?|admin|auth|login|upload|download|files?)[A-Za-z0-9_./:{}?=&${}-]*["'\'']|[[:space:]]/(api|graphql|v[0-9]+)[A-Za-z0-9_./:{}?=&${}-]*' \
        "$API_PROBE" "$API_CANDIDATES" "$DOCS" \
        2>/dev/null |
        sed 's/["'\'']//g' |
        sort -u |
        head -n 2000 || true

} > "$API_PATHS"

# ------------------------------------------------------------
# Extract GraphQL indicators
# ------------------------------------------------------------

GRAPHQL="$WEB_DIR/graphql_indicators.txt"

{
    grep -RniE \
        'graphql|graphiql|__schema|__type|query[[:space:]]+[A-Za-z_]|mutation[[:space:]]+[A-Za-z_]|subscription[[:space:]]+[A-Za-z_]' \
        "$TARGET_DIR/web" \
        --include='*.txt' \
        2>/dev/null |
        head -n 300 || true

} > "$GRAPHQL"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_API_SUMMARY.txt"

{
    echo "============================================================"
    echo "                WEB API DISCOVERY SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "API probe results:"
    cat "$API_PROBE" 2>/dev/null || true

    echo
    echo "API candidates:"
    cat "$API_CANDIDATES" 2>/dev/null || true

    echo
    echo "API paths:"
    cat "$API_PATHS" 2>/dev/null || true

    echo
    echo "GraphQL indicators:"
    cat "$GRAPHQL" 2>/dev/null || true

    echo
    echo "IMPORTANT:"
    echo "This module performs discovery and metadata collection."
    echo "It does not mutate API data or automatically execute API"
    echo "operations. Validate authorization and methods manually."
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

ok "Web API discovery completed."
ok "Results saved to: $WEB_DIR"

echo