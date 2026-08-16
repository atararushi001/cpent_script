#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Assessment Report Consolidator
#
# Usage:
#   ./web_report.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Consolidates scanner/enumeration output; does not exploit.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_ROOT="$TARGET_DIR/web"
REPORT_DIR="$WEB_ROOT/18_report"
mkdir -p "$REPORT_DIR"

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
echo "                 WEB ASSESSMENT REPORT"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Source: $WEB_ROOT"
echo "Output: $REPORT_DIR"
echo

REPORT="$REPORT_DIR/WEB_ASSESSMENT_REPORT.txt"

log "Consolidating web assessment results..."

{
    echo "============================================================"
    echo "                 WEB ASSESSMENT REPORT"
    echo "============================================================"
    echo "Target : $TARGET"
    echo "Date   : $(date)"
    echo "Scope  : Authorized assessment"
    echo "============================================================"
    echo

    echo "1. WEB DISCOVERY"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/01_discovery/WEB_DISCOVERY_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/01_discovery/WEB_DISCOVERY_SUMMARY.txt"
    else
        echo "No discovery summary found."
    fi
    echo

    echo "2. TECHNOLOGY / VERSION FINGERPRINT"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/02_fingerprint/WEB_FINGERPRINT_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/02_fingerprint/WEB_FINGERPRINT_SUMMARY.txt"
    else
        echo "No fingerprint summary found."
    fi
    echo

    echo "3. DIRECTORY / FILE ENUMERATION"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/03_directories/WEB_DIRS_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/03_directories/WEB_DIRS_SUMMARY.txt"
    else
        echo "No directory enumeration summary found."
    fi
    echo

    echo "4. SENSITIVE FILE DISCOVERY"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/04_files/WEB_FILES_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/04_files/WEB_FILES_SUMMARY.txt"
    else
        echo "No sensitive-file summary found."
    fi
    echo

    echo "5. VIRTUAL HOST DISCOVERY"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/05_vhosts/WEB_VHOST_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/05_vhosts/WEB_VHOST_SUMMARY.txt"
    else
        echo "No VHost summary found."
    fi
    echo

    echo "6. SUBDOMAIN DISCOVERY"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/06_subdomains/WEB_SUBDOMAIN_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/06_subdomains/WEB_SUBDOMAIN_SUMMARY.txt"
    else
        echo "No subdomain summary found."
    fi
    echo

    echo "7. WEB CRAWL / ENDPOINT DISCOVERY"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/07_crawl/WEB_CRAWL_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/07_crawl/WEB_CRAWL_SUMMARY.txt"
    else
        echo "No crawl summary found."
    fi
    echo

    echo "8. JAVASCRIPT ANALYSIS"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/08_javascript/WEB_JS_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/08_javascript/WEB_JS_SUMMARY.txt"
    else
        echo "No JavaScript summary found."
    fi
    echo

    echo "9. API DISCOVERY"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/09_api/WEB_API_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/09_api/WEB_API_SUMMARY.txt"
    else
        echo "No API summary found."
    fi
    echo

    echo "10. SECURITY HEADERS / HTTP CONFIGURATION"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/10_headers/WEB_HEADERS_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/10_headers/WEB_HEADERS_SUMMARY.txt"
    else
        echo "No header summary found."
    fi
    echo

    echo "11. CORS"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/11_cors/WEB_CORS_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/11_cors/WEB_CORS_SUMMARY.txt"
    else
        echo "No CORS summary found."
    fi
    echo

    echo "12. AUTHENTICATION / SESSION"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/12_authentication/WEB_AUTH_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/12_authentication/WEB_AUTH_SUMMARY.txt"
    else
        echo "No authentication summary found."
    fi
    echo

    echo "13. TLS / SSL"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/13_tls/WEB_TLS_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/13_tls/WEB_TLS_SUMMARY.txt"
    else
        echo "No TLS summary found."
    fi
    echo

    echo "14. NUCLEI"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/14_nuclei/WEB_NUCLEI_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/14_nuclei/WEB_NUCLEI_SUMMARY.txt"
    else
        echo "No Nuclei summary found."
    fi
    echo

    echo "15. NIKTO"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/15_nikto/WEB_NIKTO_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/15_nikto/WEB_NIKTO_SUMMARY.txt"
    else
        echo "No Nikto summary found."
    fi
    echo

    echo "16. HTTP NMAP"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/16_nmap_http/WEB_NMAP_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/16_nmap_http/WEB_NMAP_SUMMARY.txt"
    else
        echo "No HTTP Nmap summary found."
    fi
    echo

    echo "17. SEARCHSPLOIT / EXPLOIT-DB LOOKUP"
    echo "------------------------------------------------------------"
    if [[ -f "$WEB_ROOT/17_searchsploit/WEB_SEARCHSPLOIT_SUMMARY.txt" ]]; then
        cat "$WEB_ROOT/17_searchsploit/WEB_SEARCHSPLOIT_SUMMARY.txt"
    else
        echo "No SearchSploit summary found."
    fi
    echo

    echo "============================================================"
    echo "                     MANUAL REVIEW"
    echo "============================================================"
    echo
    echo "Before reporting any finding, record:"
    echo
    echo "  [ ] Affected URL/host/port"
    echo "  [ ] HTTP method"
    echo "  [ ] Parameter/input"
    echo "  [ ] Evidence/request/response"
    echo "  [ ] Exact product/version"
    echo "  [ ] Security impact"
    echo "  [ ] Reproducibility"
    echo "  [ ] Appropriate severity"
    echo "  [ ] Remediation"
    echo
    echo "Scanner output is not automatically a confirmed vulnerability."
    echo "============================================================"

} > "$REPORT"

# ------------------------------------------------------------
# Quick machine-readable index
# ------------------------------------------------------------

INDEX="$REPORT_DIR/finding_index.txt"

{
    echo "WEB FINDING INDEX"
    echo "Target: $TARGET"
    echo "Generated: $(date)"
    echo

    grep -RhiE \
        'CVE-[0-9]{4}-[0-9]+|critical|high|medium|low|vulnerab|misconfig|exposure|disclos|interesting' \
        "$WEB_ROOT"/0{1,2}_* "$WEB_ROOT"/1[0-7]_* \
        2>/dev/null |
        head -n 2000 || true

} > "$INDEX"

# ------------------------------------------------------------
# Module status
# ------------------------------------------------------------

STATUS="$REPORT_DIR/module_status.txt"

{
    echo "WEB MODULE STATUS"
    echo "Target: $TARGET"
    echo

    for DIR in "$WEB_ROOT"/0[1-9]_* "$WEB_ROOT"/1[0-7]_*; do
        [[ -d "$DIR" ]] || continue

        NAME="$(basename "$DIR")"

        if find "$DIR" -maxdepth 1 -type f 2>/dev/null | grep -q .; then
            echo "[DONE] $NAME"
        else
            echo "[EMPTY] $NAME"
        fi
    done

} > "$STATUS"

ok "Web report created."
ok "Report: $REPORT"
ok "Finding index: $INDEX"
ok "Module status: $STATUS"

echo