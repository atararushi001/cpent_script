#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web SearchSploit / Exploit-DB Lookup
#
# Usage:
#   ./web_searchsploit.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Lookup only - this module does NOT execute exploits.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/17_searchsploit"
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
echo "             WEB SEARCHSPLOIT / EXPLOIT-DB LOOKUP"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

if ! command -v searchsploit >/dev/null 2>&1; then
    warn "searchsploit is not installed."
    echo "Install/update Exploit-DB in your authorized Linux environment."
    exit 1
fi

TERMS="$WEB_DIR/search_terms.txt"
: > "$TERMS"

# ------------------------------------------------------------
# Extract technology/version information from previous modules
# ------------------------------------------------------------

log "Collecting web technology/version candidates..."

grep -RhiE \
    'Apache httpd[[:space:]]+[0-9][0-9A-Za-z._-]*|nginx[[:space:]]+[0-9][0-9A-Za-z._-]*|OpenSSH[[:space:]_-]+[0-9][0-9A-Za-z._-]*|PHP[/[:space:]]+[0-9][0-9A-Za-z._-]*|Microsoft-IIS[/[:space:]]+[0-9][0-9A-Za-z._-]*|Tomcat[/[:space:]]+[0-9][0-9A-Za-z._-]*|WordPress[[:space:]]+[0-9][0-9A-Za-z._-]*|Drupal[[:space:]]+[0-9][0-9A-Za-z._-]*|Joomla[[:space:]]+[0-9][0-9A-Za-z._-]*|Laravel[[:space:]]+[0-9][0-9A-Za-z._-]*|Django[[:space:]]+[0-9][0-9A-Za-z._-]*|Grafana[[:space:]]+[0-9][0-9A-Za-z._-]*|Jenkins[[:space:]]+[0-9][0-9A-Za-z._-]*|CVE-[0-9]{4}-[0-9]+' \
    "$TARGET_DIR/web/02_fingerprint" \
    "$TARGET_DIR/web/14_nuclei" \
    "$TARGET_DIR/web/15_nikto" \
    "$TARGET_DIR/web/16_nmap_http" \
    2>/dev/null |
    sed 's/^[[:space:]]*//' |
    sort -fu |
    head -n 500 > "$TERMS" || true

# Add CVEs explicitly.
grep -RhoE \
    'CVE-[0-9]{4}-[0-9]{4,7}' \
    "$TARGET_DIR/web" \
    2>/dev/null |
    sort -fu >> "$TERMS" || true

sort -fu "$TERMS" -o "$TERMS"

if [[ ! -s "$TERMS" ]]; then
    warn "No version/CVE candidates were found automatically."
    echo "Review web/02_fingerprint and web/14_nuclei manually."
    exit 0
fi

ok "Search terms collected."

# ------------------------------------------------------------
# Search local Exploit-DB
# ------------------------------------------------------------

RESULTS="$WEB_DIR/searchsploit_results.txt"
: > "$RESULTS"

log "Searching local Exploit-DB..."

while IFS= read -r TERM; do
    [[ -z "$TERM" ]] && continue

    {
        echo
        echo "============================================================"
        echo "SEARCH TERM: $TERM"
        echo "============================================================"

        searchsploit \
            --disable-colour \
            "$TERM" \
            2>&1 || true

    } >> "$RESULTS"

done < "$TERMS"

ok "SearchSploit results saved."

# ------------------------------------------------------------
# Create candidate index
# ------------------------------------------------------------

INDEX="$WEB_DIR/exploit_candidates.txt"

{
    echo "============================================================"
    echo "WEB EXPLOIT CANDIDATE INDEX"
    echo "============================================================"
    echo
    grep -Ei \
        'EDB-ID|CVE-[0-9]{4}-[0-9]+|Exploit|Remote|WebApps|DoS|Shellcodes' \
        "$RESULTS" \
        2>/dev/null |
        head -n 1000 || true

} > "$INDEX"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_SEARCHSPLOIT_SUMMARY.txt"

{
    echo "============================================================"
    echo "            WEB SEARCHSPLOIT SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Technology/version/CVE search terms:"
    cat "$TERMS"

    echo
    echo "Potential Exploit-DB candidates:"
    cat "$INDEX"

    echo
    echo "IMPORTANT:"
    echo "Exploit-DB matches are lookup results only. A matching exploit"
    echo "does not prove that the target is vulnerable. Verify the exact"
    echo "product/version/configuration and authorization before testing."
    echo
    echo "This module does NOT execute exploits."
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

ok "Web SearchSploit lookup completed."
ok "Results saved to: $WEB_DIR"

echo