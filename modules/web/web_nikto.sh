#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Nikto Web Server Assessment
#
# Usage:
#   ./web_nikto.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Scanner-based assessment; validate findings manually.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/15_nikto"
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
echo "                  NIKTO WEB ASSESSMENT"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

if ! command -v nikto >/dev/null 2>&1; then
    err "Nikto is not installed."
    exit 1
fi

URLS="$TARGET_DIR/web/01_discovery/url_candidates.txt"

if [[ ! -s "$URLS" ]]; then
    URLS="$WEB_DIR/nikto_targets.txt"

    cat > "$URLS" <<EOF
http://$TARGET/
https://$TARGET/
http://$TARGET:8000/
http://$TARGET:8080/
https://$TARGET:8443/
EOF

    warn "No discovery URL list found; using common URLs."
fi

INPUT="$WEB_DIR/nikto_targets.txt"

grep -E '^https?://' "$URLS" |
    sed 's/[[:space:]]*$//' |
    sort -u > "$INPUT"

if [[ ! -s "$INPUT" ]]; then
    warn "No HTTP targets found."
    exit 0
fi

# ------------------------------------------------------------
# Run Nikto
# ------------------------------------------------------------

log "Running Nikto against discovered web targets..."

RESULTS="$WEB_DIR/nikto_results.txt"
ERRORS="$WEB_DIR/nikto_errors.txt"

: > "$RESULTS"
: > "$ERRORS"

while IFS= read -r URL; do
    [[ -z "$URL" ]] && continue

    {
        echo
        echo "============================================================"
        echo "TARGET: $URL"
        echo "============================================================"

        nikto \
            -h "$URL" \
            -nointeractive \
            -ask no \
            -Display V \
            2>> "$ERRORS" || true

    } >> "$RESULTS"

done < "$INPUT"

ok "Nikto scan completed."

# ------------------------------------------------------------
# Extract important findings
# ------------------------------------------------------------

log "Creating finding index..."

INDEX="$WEB_DIR/nikto_findings.txt"

grep -Ei \
    'OSVDB|CVE-|vulnerab|outdated|disclos|backup|config|admin|login|dangerous|interesting|directory indexing|server-status|phpinfo|default|uncommon header|method|allowed' \
    "$RESULTS" \
    2>/dev/null |
    head -n 1000 > "$INDEX" || true

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_NIKTO_SUMMARY.txt"

{
    echo "============================================================"
    echo "                  NIKTO ASSESSMENT SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo

    echo "Targets scanned:"
    cat "$INPUT"

    echo
    echo "Potentially interesting findings:"
    cat "$INDEX" 2>/dev/null || true

    echo
    echo "IMPORTANT:"
    echo "Nikto reports scanner observations. Confirm the exact endpoint,"
    echo "software version, configuration, and actual security impact"
    echo "before reporting a vulnerability."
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

ok "Nikto assessment completed."
ok "Results saved to: $WEB_DIR"

echo