#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Technology / Version Fingerprinting
#
# Usage:
#   ./web_fingerprint.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Fingerprinting and enumeration only - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/02_fingerprint"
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
echo "             WEB TECHNOLOGY / VERSION FINGERPRINT"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

# ------------------------------------------------------------
# Reuse URL candidates from discovery when available
# ------------------------------------------------------------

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

    warn "No discovery URL list found; using common URL candidates."
fi

# ------------------------------------------------------------
# HTTP headers and response fingerprinting
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Collecting HTTP headers and response fingerprints..."

    {
        while IFS= read -r URL; do
            [[ -z "$URL" ]] && continue

            echo "============================================================"
            echo "URL: $URL"
            echo "============================================================"

            curl \
                -k \
                -sS \
                -L \
                --max-time 8 \
                -D - \
                -o /tmp/cpent_fp_body_$$ \
                "$URL" || true

            echo
            echo "----- BODY TECHNOLOGY MARKERS -----"

            if [[ -f /tmp/cpent_fp_body_$$ ]]; then
                grep -Eio \
                    'WordPress|Drupal|Joomla|Laravel|Django|Flask|Rails|Next\.js|Nuxt|React|Angular|Vue|jQuery|Bootstrap|PHP|ASP\.NET|Express|Node\.js|Tomcat|Spring|Struts|Grafana|Jenkins|GitLab|Swagger|OpenAPI|GraphQL' \
                    /tmp/cpent_fp_body_$$ |
                    sort -fu |
                    head -n 100 || true
            fi

            rm -f /tmp/cpent_fp_body_$$
            echo

        done < "$URLS"
    } > "$WEB_DIR/http_fingerprint.txt" 2>&1

    ok "HTTP fingerprint saved."

else
    warn "curl is not installed."
fi

# ------------------------------------------------------------
# WhatWeb
# ------------------------------------------------------------

if command -v whatweb >/dev/null 2>&1; then

    log "Running WhatWeb..."

    : > "$WEB_DIR/whatweb.txt"

    while IFS= read -r URL; do
        [[ -z "$URL" ]] && continue

        echo "============================================================" >> "$WEB_DIR/whatweb.txt"
        echo "URL: $URL" >> "$WEB_DIR/whatweb.txt"
        echo "============================================================" >> "$WEB_DIR/whatweb.txt"

        whatweb \
            --no-errors \
            --color=never \
            "$URL" \
            >> "$WEB_DIR/whatweb.txt" 2>&1 || true

        echo >> "$WEB_DIR/whatweb.txt"

    done < "$URLS"

    ok "WhatWeb fingerprint saved."

else
    warn "WhatWeb is not installed."
fi

# ------------------------------------------------------------
# Nmap HTTP fingerprinting
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Running Nmap HTTP fingerprinting..."

    nmap \
        -Pn \
        -n \
        -p 80,81,443,3000,5000,5001,7001,8000,8008,8080,8081,8088,8443,8888,9000 \
        -sV \
        --script http-title,http-server-header,http-generator \
        "$TARGET" \
        -oN "$WEB_DIR/nmap_fingerprint.txt" \
        2>&1 || true

    ok "Nmap fingerprint saved."

fi

# ------------------------------------------------------------
# Technology/version extraction
# ------------------------------------------------------------

log "Extracting technology and version candidates..."

{
    echo "============================================================"
    echo "WEB TECHNOLOGY / VERSION CANDIDATES"
    echo "============================================================"

    grep -RhiE \
        'Apache|nginx|Microsoft-IIS|OpenResty|Caddy|LiteSpeed|PHP/[0-9]|ASP\.NET|Node\.js|Express|Tomcat|Jetty|Spring|Laravel|Django|Flask|Rails|WordPress|Drupal|Joomla|Next\.js|Nuxt|React|Angular|Vue|jQuery|Bootstrap|Grafana|Jenkins|GitLab|Swagger|OpenAPI|GraphQL' \
        "$WEB_DIR"/*.txt \
        2>/dev/null |
        sort -fu |
        head -n 500 || true

} > "$WEB_DIR/technology_candidates.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_FINGERPRINT_SUMMARY.txt"

{
    echo "============================================================"
    echo "           WEB TECHNOLOGY / VERSION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Technology/version candidates:"
    cat "$WEB_DIR/technology_candidates.txt" 2>/dev/null || true

    echo
    echo "Server/X-Powered-By indicators:"
    grep -RhiE \
        '^server:|^x-powered-by:|^x-generator:|^x-aspnet' \
        "$WEB_DIR"/*.txt \
        2>/dev/null |
        head -n 150 || true

    echo
    echo "Potential application indicators:"
    grep -RhiE \
        'WordPress|Drupal|Joomla|Laravel|Django|Flask|Rails|Next\.js|Nuxt|React|Angular|Vue|Swagger|OpenAPI|GraphQL' \
        "$WEB_DIR"/*.txt \
        2>/dev/null |
        sort -fu |
        head -n 150 || true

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

ok "Web fingerprinting completed."
ok "Results saved to: $WEB_DIR"

echo