#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Nuclei Web Vulnerability / Misconfiguration
#
# Usage:
#   ./web_nuclei.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Scanner-based assessment; review and validate findings manually.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/14_nuclei"
mkdir -p "$WEB_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
err()  { echo -e "${RED}[-]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "              NUCLEI WEB ASSESSMENT MODULE"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

if ! command -v nuclei >/dev/null 2>&1; then
    err "nuclei is not installed."
    echo "Install Nuclei and its templates in your authorized lab environment."
    exit 1
fi

URLS="$TARGET_DIR/web/01_discovery/url_candidates.txt"
CRAWL_URLS="$TARGET_DIR/web/07_crawl/katana_urls.txt"
INPUT="$WEB_DIR/nuclei_targets.txt"

: > "$INPUT"

# ------------------------------------------------------------
# Build target list from discovery/crawl results
# ------------------------------------------------------------

if [[ -f "$URLS" ]]; then
    cat "$URLS" >> "$INPUT"
fi

if [[ -f "$CRAWL_URLS" ]]; then
    cat "$CRAWL_URLS" >> "$INPUT"
fi

# Include resolved subdomains where available.
if [[ -f "$TARGET_DIR/web/06_subdomains/all_subdomains.txt" ]]; then
    while IFS= read -r HOST; do
        [[ -z "$HOST" ]] && continue
        echo "https://$HOST/"
        echo "http://$HOST/"
    done < "$TARGET_DIR/web/06_subdomains/all_subdomains.txt" >> "$INPUT"
fi

# Remove obvious malformed entries and duplicates.
grep -E '^https?://' "$INPUT" 2>/dev/null |
    sed 's/[[:space:]]*$//' |
    sort -u > "$INPUT.tmp"

mv "$INPUT.tmp" "$INPUT"

if [[ ! -s "$INPUT" ]]; then
    warn "No web URLs were found."
    echo "Run web_discovery.sh/web_crawl.sh first."
    exit 0
fi

ok "Nuclei targets: $(wc -l < "$INPUT")"

# ------------------------------------------------------------
# Template availability
# ------------------------------------------------------------

TEMPLATE_DIR="${NUCLEI_TEMPLATES:-}"

if [[ -n "$TEMPLATE_DIR" && -d "$TEMPLATE_DIR" ]]; then
    log "Using Nuclei templates: $TEMPLATE_DIR"
else
    log "Using Nuclei's configured/default template location."
fi

# ------------------------------------------------------------
# General web assessment
# ------------------------------------------------------------

log "Running conservative web vulnerability/misconfiguration scan..."

nuclei \
    -l "$INPUT" \
    -severity info,low,medium,high,critical \
    -stats \
    -silent \
    -no-color \
    -rate-limit 50 \
    -c 20 \
    -timeout 10 \
    -retries 1 \
    -o "$WEB_DIR/nuclei_results.txt" \
    2> "$WEB_DIR/nuclei_errors.txt" || true

ok "Nuclei scan completed."

# ------------------------------------------------------------
# Categorize findings
# ------------------------------------------------------------

log "Categorizing Nuclei findings..."

for SEVERITY in info low medium high critical; do
    grep -Ei \
        "(^|[^a-z])$SEVERITY([^a-z]|$)" \
        "$WEB_DIR/nuclei_results.txt" \
        2>/dev/null |
        head -n 500 > "$WEB_DIR/${SEVERITY}_findings.txt" || true
done

# Technology/CVE indicators
grep -Ei \
    'CVE-[0-9]{4}-[0-9]+|exposure|misconfig|takeover|default-login|panel|debug|backup|config|disclosure' \
    "$WEB_DIR/nuclei_results.txt" \
    2>/dev/null |
    head -n 1000 > "$WEB_DIR/interesting_findings.txt" || true

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_NUCLEI_SUMMARY.txt"

{
    echo "============================================================"
    echo "                 NUCLEI WEB ASSESSMENT"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Target count:"
    wc -l "$INPUT"
    echo
    echo "Findings by severity:"
    for SEVERITY in info low medium high critical; do
        COUNT="$(wc -l < "$WEB_DIR/${SEVERITY}_findings.txt" 2>/dev/null || echo 0)"
        echo "  $SEVERITY: $COUNT"
    done

    echo
    echo "Interesting findings:"
    cat "$WEB_DIR/interesting_findings.txt" 2>/dev/null || true

    echo
    echo "IMPORTANT:"
    echo "Nuclei results are scanner findings/candidates. Confirm the"
    echo "affected endpoint, version, configuration, and exploitability"
    echo "manually before reporting a vulnerability."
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

ok "Nuclei assessment completed."
ok "Results saved to: $WEB_DIR"

echo