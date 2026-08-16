#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Toolkit Validation Module
#
# Usage:
#   ./validate_toolkit.sh [TOOLKIT_DIRECTORY]
#
# Checks module presence, executability, shell syntax, and
# referenced commands. It does not scan or attack any target.
# ============================================================

set -u
set -o pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
MODULE_DIR="$ROOT/modules"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
fail() { echo -e "${RED}[-]${NC} $1"; }
log()  { echo -e "${BLUE}[*]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "                 CPENT TOOLKIT VALIDATOR"
echo "============================================================"
echo -e "${NC}"

echo "Toolkit: $ROOT"
echo "Modules: $MODULE_DIR"
echo

ERRORS=0
WARNINGS=0

if [[ ! -d "$MODULE_DIR" ]]; then
    fail "modules directory not found."
    exit 1
fi

# ------------------------------------------------------------
# Required module list
# ------------------------------------------------------------

EXPECTED=(
    recon.sh
    udp_enum.sh
    db_enum.sh
    snmp_enum.sh
    telnet_enum.sh
    rdp_enum.sh
    winrm_enum.sh
    vnc_enum.sh
    iis_enum.sh
    http_enum.sh
    enum_web_paths.sh
    enum_subdomains.sh
    nfs_enum.sh
    smb_enum.sh
    ssh_enum.sh
    ftp_enum.sh
    smtp_enum.sh
    ldap_enum.sh
    kerberos_enum.sh
    rpc_enum.sh
    mysql_enum.sh
    mssql_enum.sh
    postgres_enum.sh
    redis_enum.sh
    dns_enum.sh
    nmap_vuln.sh
    tls_enum.sh
    web_tech.sh
    host_info.sh
    report.sh
    searchsploit.sh
    credential_audit.sh
)

log "Checking expected modules..."

for module in "${EXPECTED[@]}"; do
    path="$MODULE_DIR/$module"

    if [[ ! -f "$path" ]]; then
        fail "Missing: $module"
        ERRORS=$((ERRORS + 1))
        continue
    fi

    if [[ ! -x "$path" ]]; then
        warn "Not executable: $module"
        WARNINGS=$((WARNINGS + 1))
    fi

    if command -v bash >/dev/null 2>&1; then
        if bash -n "$path" 2>/dev/null; then
            ok "$module syntax OK"
        else
            fail "$module has shell syntax errors"
            ERRORS=$((ERRORS + 1))
        fi
    fi
done

# ------------------------------------------------------------
# Validate main orchestrator
# ------------------------------------------------------------

CPENT="$ROOT/cpent.sh"

echo
log "Checking main orchestrator..."

if [[ ! -f "$CPENT" ]]; then
    fail "cpent.sh is missing."
    ERRORS=$((ERRORS + 1))
else
    if [[ ! -x "$CPENT" ]]; then
        warn "cpent.sh is not executable."
        WARNINGS=$((WARNINGS + 1))
    fi

    if bash -n "$CPENT" 2>/dev/null; then
        ok "cpent.sh syntax OK"
    else
        fail "cpent.sh has shell syntax errors"
        ERRORS=$((ERRORS + 1))
    fi

    log "Checking module references in cpent.sh..."

    while IFS= read -r module; do
        [[ -z "$module" ]] && continue

        if [[ ! -f "$MODULE_DIR/$module" ]]; then
            fail "cpent.sh references missing module: $module"
            ERRORS=$((ERRORS + 1))
        fi
    done < <(
        grep -oE 'run_module "[^"]+"' "$CPENT" 2>/dev/null |
        sed -E 's/run_module "([^"]+)"/\1/'
    )
fi

# ------------------------------------------------------------
# Check common command availability
# ------------------------------------------------------------

echo
log "Checking common dependencies..."

COMMANDS=(
    bash
    nmap
    curl
    grep
    sed
    awk
    find
    python3
)

for cmd in "${COMMANDS[@]}"; do
    if command -v "$cmd" >/dev/null 2>&1; then
        ok "$cmd"
    else
        warn "$cmd not found"
        WARNINGS=$((WARNINGS + 1))
    fi
done

# Optional commands
OPTIONAL=(
    dig
    nc
    ncat
    openssl
    ldapsearch
    rpcinfo
    mysql
    sqlcmd
    psql
    redis-cli
    searchsploit
    whatweb
)

echo
log "Checking optional tools..."

for cmd in "${OPTIONAL[@]}"; do
    if command -v "$cmd" >/dev/null 2>&1; then
        ok "$cmd"
    else
        warn "$cmd not installed"
        WARNINGS=$((WARNINGS + 1))
    fi
done

# ------------------------------------------------------------
# Final result
# ------------------------------------------------------------

echo
echo "============================================================"
echo "VALIDATION RESULT"
echo "============================================================"
echo "Errors  : $ERRORS"
echo "Warnings: $WARNINGS"
echo

if [[ "$ERRORS" -eq 0 ]]; then
    ok "Toolkit structure and shell syntax checks passed."
    echo
    echo "Warnings are normally missing optional tools or executable bits."
    exit 0
else
    fail "Validation found $ERRORS error(s). Fix them before relying on the toolkit."
    exit 1
fi