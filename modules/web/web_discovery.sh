#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Discovery Module
#
# Usage:
#   ./web_discovery.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Discovery and enumeration only - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/01_discovery"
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
echo "                    WEB DISCOVERY"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

# ------------------------------------------------------------
# Common HTTP/HTTPS ports
# ------------------------------------------------------------

if command -v nmap >/dev/null 2>&1; then

    log "Discovering common web services..."

    nmap \
        -Pn \
        -n \
        -p 80,81,443,3000,5000,5001,7001,8000,8008,8080,8081,8088,8443,8888,9000 \
        -sV \
        --reason \
        "$TARGET" \
        -oN "$WEB_DIR/web_ports.txt" \
        2>&1

    ok "Web port results saved."

else
    warn "Nmap is not installed."
fi

# ------------------------------------------------------------
# Build URL candidates from open ports
# ------------------------------------------------------------

log "Building URL candidates..."

URLS="$WEB_DIR/url_candidates.txt"
: > "$URLS"

if [[ -f "$WEB_DIR/web_ports.txt" ]]; then

    while read -r PORT PROTO STATE SERVICE REST; do
        [[ "$PORT" =~ ^[0-9]+/tcp$ ]] || continue
        [[ "$STATE" == "open" ]] || continue

        PORT_NUM="${PORT%/tcp}"

        case "$PORT_NUM" in
            443|8443)
                echo "https://$TARGET:$PORT_NUM/"
                ;;
            80)
                echo "http://$TARGET/"
                ;;
            *)
                echo "http://$TARGET:$PORT_NUM/"
                ;;
        esac

    done < "$WEB_DIR/web_ports.txt" |
    sort -u > "$URLS"

fi

ok "URL candidates saved."

# ------------------------------------------------------------
# Probe HTTP status/title/headers
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1 && [[ -s "$URLS" ]]; then

    log "Probing discovered web endpoints..."

    RESULTS="$WEB_DIR/http_probe.txt"
    : > "$RESULTS"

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
                --max-time 8 \
                -D - \
                -o /dev/null \
                "$URL" || true

            echo

        } >> "$RESULTS"

    done < "$URLS"

    ok "HTTP probe results saved."

else
    warn "curl unavailable or no web URLs were discovered."
fi

# ------------------------------------------------------------
# Check standard discovery files
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1 && [[ -s "$URLS" ]]; then

    log "Checking robots.txt and sitemap.xml..."

    {
        while IFS= read -r URL; do
            [[ -z "$URL" ]] && continue

            BASE="${URL%/}"

            echo "============================================================"
            echo "$BASE/robots.txt"
            echo "============================================================"
            curl -k -sS --max-time 8 "$BASE/robots.txt" || true

            echo
            echo "============================================================"
            echo "$BASE/sitemap.xml"
            echo "============================================================"
            curl -k -sS --max-time 8 "$BASE/sitemap.xml" || true

            echo

        done < "$URLS"
    } > "$WEB_DIR/standard_files.txt"

    ok "robots.txt/sitemap.xml checks saved."

fi

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_DISCOVERY_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  WEB DISCOVERY SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Discovered web ports:"
    grep -E \
        '^[0-9]+/tcp[[:space:]]+open[[:space:]]+' \
        "$WEB_DIR/web_ports.txt" \
        2>/dev/null || true

    echo
    echo "URL candidates:"
    cat "$URLS" 2>/dev/null || true

    echo
    echo "HTTP status/server indicators:"
    grep -Ei \
        '^HTTP/|^server:|^location:|^content-type:|^x-powered-by:' \
        "$WEB_DIR/http_probe.txt" \
        2>/dev/null |
        head -n 150 || true

    echo
    echo "Standard web files:"
    grep -Ei \
        'robots\.txt|sitemap\.xml|Disallow:|Allow:|<sitemap>' \
        "$WEB_DIR/standard_files.txt" \
        2>/dev/null |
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

ok "Web discovery completed."
ok "Results saved to: $WEB_DIR"

echo