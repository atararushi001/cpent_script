#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Nmap Vulnerability Enumeration Module
#
# Usage:
#   ./nmap_vuln.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Vulnerability/version assessment only - no exploitation.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

VULN_DIR="$TARGET_DIR/36_nmap_vuln"
mkdir -p "$VULN_DIR"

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
echo "              NMAP VULNERABILITY ENUMERATION"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $VULN_DIR"
echo

if ! command -v nmap >/dev/null 2>&1; then
    warn "Nmap is not installed."
    exit 1
fi

# ------------------------------------------------------------
# Quick service/version inventory
# ------------------------------------------------------------

log "Collecting service/version inventory..."

nmap \
    -Pn \
    -n \
    -sV \
    --version-light \
    --reason \
    "$TARGET" \
    -oN "$VULN_DIR/service_inventory.txt" \
    2>&1

ok "Service inventory saved."

# Read all discovered open ports if available from previous phase
PORTS_ARG=""
if [[ -f "$TARGET_DIR/02_nmap/open_tcp_ports.txt" ]]; then
    DISCOVERED_PORTS="$(cat "$TARGET_DIR/02_nmap/open_tcp_ports.txt" 2>/dev/null | tr -d ' \t\r\n')"
    if [[ -n "$DISCOVERED_PORTS" ]]; then
        PORTS_ARG="-p $DISCOVERED_PORTS"
        log "Targeting discovered open ports for vulnerability analysis: $DISCOVERED_PORTS"
    fi
fi

log "Running Nmap vulnerability & service scripts on open ports..."

nmap \
    -Pn \
    -n \
    -sV \
    ${PORTS_ARG} \
    --script "vuln,safe,auth,discovery" \
    "$TARGET" \
    -oN "$VULN_DIR/nse_vuln.txt" \
    2>&1

ok "NSE vulnerability results saved."

# ------------------------------------------------------------
# HTTP-focused checks when web ports are present
# ------------------------------------------------------------

log "Checking common HTTP ports for safe NSE findings..."

nmap \
    -Pn \
    -n \
    -p 80,443,8000,8008,8080,8081,8088,8443,8888 \
    -sV \
    --script http-title,http-server-header,http-methods \
    "$TARGET" \
    -oN "$VULN_DIR/http_checks.txt" \
    2>&1

ok "HTTP checks saved."

# ------------------------------------------------------------
# Extract candidate findings
# ------------------------------------------------------------

log "Extracting candidate findings..."

{
    echo "============================================================"
    echo "NMAP VULNERABILITY CANDIDATES"
    echo "============================================================"

    grep -RhiE \
        'VULNERABLE|State: VULNERABLE|CVE-[0-9]{4}-[0-9]+|Risk factor|vulnerab|exposure|anonymous|misconfig|weak|deprecated|obsolete' \
        "$VULN_DIR"/*.txt \
        2>/dev/null |
        head -n 300 || true

} > "$VULN_DIR/candidate_findings.txt"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$VULN_DIR/NMAP_VULN_SUMMARY.txt"

{
    echo "============================================================"
    echo "             NMAP VULNERABILITY SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "IMPORTANT:"
    echo "Nmap NSE results are leads for manual validation."
    echo "A reported CVE or vulnerable state should be verified"
    echo "against the exact service/version and target configuration."
    echo

    echo "Candidate findings:"
    cat "$VULN_DIR/candidate_findings.txt" 2>/dev/null || true

    echo
    echo "Collected files:"
    find "$VULN_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort

    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Nmap vulnerability enumeration completed."
ok "Results saved to: $VULN_DIR"

echo