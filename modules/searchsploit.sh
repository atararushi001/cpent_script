#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - SearchSploit / Exploit-DB Lookup Module
#
# Usage:
#   ./searchsploit.sh <TARGET> <TARGET_DIRECTORY>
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

OUT_DIR="$TARGET_DIR/40_searchsploit"
mkdir -p "$OUT_DIR"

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
echo "             SEARCHSPLOIT / EXPLOIT-DB LOOKUP"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $OUT_DIR"
echo

if ! command -v searchsploit >/dev/null 2>&1; then
    warn "searchsploit is not installed."
    echo "Install/update Exploit-DB on your authorized Linux environment."
    exit 1
fi

# ------------------------------------------------------------
# Collect service/version candidates from existing results
# ------------------------------------------------------------

log "Collecting service/version information from previous modules..."

CANDIDATES="$OUT_DIR/candidates.txt"

{
    grep -RhiE \
        '^[0-9]+/(tcp|udp)[[:space:]]+open[[:space:]]+' \
        "$TARGET_DIR" \
        --include='*.txt' \
        2>/dev/null || true

    grep -RhiE \
        'Apache httpd|nginx|OpenSSH|vsftpd|ProFTPD|Postfix|Exim|Samba|Microsoft IIS|Microsoft SQL Server|MySQL|MariaDB|PostgreSQL|Redis|Tomcat|PHP|WordPress|Drupal|Joomla|OpenSSL|Sudo' \
        "$TARGET_DIR" \
        --include='*.txt' \
        2>/dev/null || true
} | sort -fu > "$CANDIDATES"

# ------------------------------------------------------------
# Extract reasonable search terms
# ------------------------------------------------------------

log "Extracting software/version candidates..."

TERMS="$OUT_DIR/search_terms.txt"

python3 - "$CANDIDATES" "$TERMS" <<'PY'
import re
import sys
from pathlib import Path

src = Path(sys.argv[1])
dst = Path(sys.argv[2])

text = src.read_text(errors="replace")

patterns = [
    r'\bApache[_\s-]+httpd[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bApache[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bnginx[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bOpenSSH[_\s-]+[0-9][0-9A-Za-z.\-p]*',
    r'\bvsftpd[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bProFTPD[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bPure-FTPd[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bPostfix[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bExim[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bSendmail[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bSamba[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bMicrosoft[_\s-]+IIS[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bMicrosoft[_\s-]+SQL[_\s-]+Server[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bMariaDB[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bMySQL[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bPostgreSQL[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bRedis[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bTomcat[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bPHP[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bWordPress[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bDrupal[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bJoomla[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bSaltStack[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bSalt[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bWebmin[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bJenkins[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bWerkzeug[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bElasticsearch[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bOpenSSL[_\s-]+[0-9][0-9A-Za-z.\-]*',
    r'\bSudo[_\s-]+[0-9][0-9A-Za-z.\-]*',
]

found = set()

for pattern in patterns:
    for match in re.findall(pattern, text, flags=re.I):
        found.add(match.strip())

# Also preserve explicit CVE references for later manual review.
for cve in re.findall(r'\bCVE-\d{4}-\d{4,7}\b', text, flags=re.I):
    found.add(cve.upper())

dst.write_text("\n".join(sorted(found)) + ("\n" if found else ""))
PY

if [[ ! -s "$TERMS" ]]; then
    warn "No software/version candidates were automatically extracted."
    echo "You can manually run:"
    echo "  searchsploit <product> <version>"
else
    ok "Candidate terms saved to: $TERMS"
fi

# ------------------------------------------------------------
# Search Exploit-DB locally
# ------------------------------------------------------------

RESULTS="$OUT_DIR/searchsploit_results.txt"
: > "$RESULTS"

log "Searching the local Exploit-DB database..."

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

ok "Search results saved to: $RESULTS"

# ------------------------------------------------------------
# Extract CVEs / potentially relevant entries
# ------------------------------------------------------------

log "Creating a candidate exploit index..."

INDEX="$OUT_DIR/exploit_index.txt"

{
    echo "============================================================"
    echo "                 SEARCHSPLOIT CANDIDATE INDEX"
    echo "============================================================"
    echo
    echo "These are lookup results only. Validate the exact product,"
    echo "version, configuration, and applicability before considering"
    echo "a finding valid."
    echo

    grep -Ei \
        'CVE-[0-9]{4}-[0-9]+|EDB-ID|Exploit|Remote|Local|WebApps|DoS' \
        "$RESULTS" \
        2>/dev/null |
        head -n 500 || true

} > "$INDEX"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$OUT_DIR/SEARCHSPLOIT_SUMMARY.txt"

{
    echo "============================================================"
    echo "              SEARCHSPLOIT ENUMERATION SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Search terms:"
    cat "$TERMS" 2>/dev/null || true
    echo
    echo "Candidate exploit/CVE entries:"
    cat "$INDEX" 2>/dev/null || true
    echo
    echo "Collected files:"
    find "$OUT_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort
    echo
    echo "============================================================"

} > "$SUMMARY"

ok "SearchSploit lookup completed."
ok "Results saved to: $OUT_DIR"

echo