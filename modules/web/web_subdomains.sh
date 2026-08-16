#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Subdomain Discovery
#
# Usage:
#   ./web_subdomains.sh <TARGET> <TARGET_DIRECTORY>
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

WEB_DIR="$TARGET_DIR/web/06_subdomains"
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
echo "                  WEB SUBDOMAIN DISCOVERY"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

# ------------------------------------------------------------
# Determine whether target looks like a domain
# ------------------------------------------------------------

if [[ "$TARGET" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    warn "Target is an IP address; normal DNS subdomain discovery is skipped."
    echo "Use web_vhosts.sh for virtual-host discovery against an IP."
    exit 0
fi

# ------------------------------------------------------------
# Passive discovery with subfinder
# ------------------------------------------------------------

if command -v subfinder >/dev/null 2>&1; then

    log "Running passive subdomain discovery with subfinder..."

    subfinder \
        -d "$TARGET" \
        -silent \
        -o "$WEB_DIR/subfinder.txt" \
        2>&1 || true

    ok "subfinder results saved."

else
    warn "subfinder is not installed."
fi

# ------------------------------------------------------------
# Amass passive enumeration
# ------------------------------------------------------------

if command -v amass >/dev/null 2>&1; then

    log "Running passive Amass enumeration..."

    amass enum \
        -passive \
        -d "$TARGET" \
        -o "$WEB_DIR/amass_passive.txt" \
        2>&1 || true

    ok "Amass results saved."

else
    warn "Amass is not installed."
fi

# ------------------------------------------------------------
# Certificate transparency lookup through crt.sh
# ------------------------------------------------------------

if command -v curl >/dev/null 2>&1; then

    log "Checking certificate transparency records..."

    curl \
        -sS \
        --max-time 15 \
        "https://crt.sh/?q=%25.$TARGET&output=json" \
        -o "$WEB_DIR/crtsh.json" \
        2>/dev/null || true

    if [[ -s "$WEB_DIR/crtsh.json" ]]; then
        python3 - "$WEB_DIR/crtsh.json" "$WEB_DIR/crtsh_names.txt" "$TARGET" <<'PY'
import json
import sys
from pathlib import Path

src = Path(sys.argv[1])
dst = Path(sys.argv[2])

try:
    data = json.loads(src.read_text(errors="replace"))
except Exception:
    dst.write_text("")
    raise SystemExit

names = set()

for item in data:
    for name in str(item.get("name_value", "")).splitlines():
        name = name.strip().lower()
        if name.startswith("*."):
            name = name[2:]
        if name.endswith("." + sys.argv[3].lower()) if len(sys.argv) > 3 else True:
            names.add(name)

dst.write_text("\n".join(sorted(names)) + ("\n" if names else ""))
PY
        ok "Certificate transparency results saved."
    else
        warn "crt.sh returned no usable data."
    fi

else
    warn "curl is not installed; skipping certificate transparency lookup."
fi

# ------------------------------------------------------------
# Consolidate discovered subdomains
# ------------------------------------------------------------

log "Consolidating subdomain results..."

ALL="$WEB_DIR/all_subdomains.txt"
: > "$ALL"

for FILE in \
    "$WEB_DIR/subfinder.txt" \
    "$WEB_DIR/amass_passive.txt" \
    "$WEB_DIR/crtsh_names.txt"
do
    [[ -f "$FILE" ]] || continue

    grep -E \
        "^[A-Za-z0-9*_.-]+\.$(printf '%s' "$TARGET" | sed 's/[.[\*^$()+?{|\\]/\\&/g')$" \
        "$FILE" \
        2>/dev/null || true
done |
sed 's/^\*\.\?//' |
sort -fu > "$ALL"

# ------------------------------------------------------------
# Resolve discovered hosts
# ------------------------------------------------------------

log "Resolving discovered subdomains..."

RESOLVED="$WEB_DIR/resolved_subdomains.txt"
: > "$RESOLVED"

while IFS= read -r HOST; do
    [[ -z "$HOST" ]] && continue

    if command -v dig >/dev/null 2>&1; then
        IPS="$(dig +short A "$HOST" 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | tr '\n' ' ')"

        if [[ -n "$IPS" ]]; then
            echo "$HOST -> $IPS" >> "$RESOLVED"
        fi

    elif command -v getent >/dev/null 2>&1; then
        IPS="$(getent ahostsv4 "$HOST" 2>/dev/null | awk '{print $1}' | sort -u | tr '\n' ' ')"

        if [[ -n "$IPS" ]]; then
            echo "$HOST -> $IPS" >> "$RESOLVED"
        fi
    fi

done < "$ALL"

ok "Resolved subdomains saved."

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_SUBDOMAIN_SUMMARY.txt"

{
    echo "============================================================"
    echo "               WEB SUBDOMAIN DISCOVERY SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Discovered subdomains:"
    cat "$ALL" 2>/dev/null || true
    echo
    echo "Resolved subdomains:"
    cat "$RESOLVED" 2>/dev/null || true
    echo
    echo "IMPORTANT:"
    echo "Passive sources can contain stale or unrelated entries."
    echo "Verify ownership/relevance before further testing."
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

ok "Web subdomain discovery completed."
ok "Results saved to: $WEB_DIR"

echo