#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Consolidated Report Module
#
# Usage:
#   ./report.sh <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# This module only consolidates previously collected results.
# ============================================================

set -u
set -o pipefail

TARGET_DIR="${1:-}"

if [[ -z "$TARGET_DIR" || ! -d "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET_DIRECTORY>"
    exit 1
fi

REPORT_DIR="$TARGET_DIR/report"
mkdir -p "$REPORT_DIR"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }

REPORT="$REPORT_DIR/CPENT_REPORT.txt"
HTML="$REPORT_DIR/CPENT_REPORT.html"

log "Building consolidated report..."

{
    echo "============================================================"
    echo "                 CPENT ENUMERATION REPORT"
    echo "============================================================"
    echo "Target directory: $TARGET_DIR"
    echo "Generated      : $(date)"
    echo
    echo "IMPORTANT: This report contains automated enumeration leads."
    echo "Findings must be manually validated before exploitation or"
    echo "risk classification."
    echo "============================================================"
    echo

    for SUMMARY in "$TARGET_DIR"/*/*_SUMMARY.txt; do
        [[ -f "$SUMMARY" ]] || continue

        echo
        echo "############################################################"
        echo "# $(basename "$(dirname "$SUMMARY")")"
        echo "############################################################"
        echo

        cat "$SUMMARY"

        echo
    done

    echo
    echo "============================================================"
    echo "                  END OF CPENT REPORT"
    echo "============================================================"

} > "$REPORT"

ok "Text report created: $REPORT"

# ------------------------------------------------------------
# HTML report
# ------------------------------------------------------------

log "Building HTML report..."

python3 - "$REPORT" "$HTML" <<'PY'
import html
import sys
from pathlib import Path

src = Path(sys.argv[1])
dst = Path(sys.argv[2])

text = src.read_text(errors="replace")

document = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>CPENT Enumeration Report</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
body {
    font-family: system-ui, sans-serif;
    margin: 2rem;
    line-height: 1.45;
}
pre {
    white-space: pre-wrap;
    word-break: break-word;
}
h1 { margin-bottom: .25rem; }
.meta { color: #555; }
</style>
</head>
<body>
<h1>CPENT Enumeration Report</h1>
<p class="meta">Generated from collected module results.</p>
<pre>""" + html.escape(text) + """</pre>
</body>
</html>
"""

dst.write_text(document)
PY

ok "HTML report created: $HTML"

# ------------------------------------------------------------
# Quick finding index
# ------------------------------------------------------------

log "Creating finding index..."

{
    echo "============================================================"
    echo "                    FINDING INDEX"
    echo "============================================================"
    echo

    grep -RhiE \
        'VULNERABLE|CVE-[0-9]{4}-[0-9]+|anonymous|no_root_squash|root_squash|SMBv1|signing|weak|deprecated|expired|self-signed|NOAUTH|Access denied|Login failed' \
        "$TARGET_DIR" \
        --include='*.txt' \
        2>/dev/null |
        head -n 500 || true

} > "$REPORT_DIR/finding_index.txt"

ok "Finding index created: $REPORT_DIR/finding_index.txt"

echo
echo "============================================================"
echo "REPORT COMPLETE"
echo "============================================================"
echo "Text : $REPORT"
echo "HTML : $HTML"
echo "Index: $REPORT_DIR/finding_index.txt"
echo