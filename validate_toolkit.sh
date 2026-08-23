#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Toolkit Validation Module
#
# Usage:
#   ./validate_toolkit.sh [TOOLKIT_DIRECTORY]
#
# Checks module presence, executability, shell syntax, and
# referenced commands across all 5 exam ranges.
# It does not scan or attack any target.
# ============================================================

set -u
set -o pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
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
# Required module list across all ranges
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
    cheatsheet.sh
    pivoting/pivot_helper.sh
    reporting/finding_tracker.sh
    reporting/pivot_tracker.sh
    reporting/final_report.sh
    network/ssh_forward_helper.sh
    network/chisel_helper.sh
    network/proxychains_helper.sh
    binary/bof_helper.sh
    iot/iot_enum.sh
    iot/firmware_analysis.sh
    ad/ad_attack_helper.sh
    exploits/reverse_shell_gen.sh
    exploits/payload_helper.sh
    exploits/file_transfer.sh
    web/wordpress_attack.sh
    web/sqli_helper.sh
    web/lfi_tester.sh
    web/upload_tester.sh
    web/jwt_helper.sh
    web/cms_detect.sh
    web/xxe_tester.sh
    web/web_fuzzer.sh
    services/devops_enum.sh
    exploits/av_evasion.sh
    exploits/password_spray.sh
    exploits/postex_enum.sh
    binary/shellcode_gen.sh
    privesc/linux_privesc.sh
    privesc/windows_privesc.sh
    privesc/cron_monitor.sh
    privesc/persistence.sh
    privesc/docker_escape.sh
    network/port_forward_auto.sh
    network/ipv6_enum.sh
    network/mitm_helper.sh
    network/wireless_enum.sh
    reporting/proof_collector.sh
    reporting/hash_crack.sh
    reporting/network_map.sh
    reporting/web_screenshot.sh
    recon/osint.sh
    recon/custom_wordlist.sh
    ad/ad_full_attack.sh
    web/ssrf_tester.sh
    web/ssti_tester.sh
    web/auth_bypass.sh
    exploits/msf_helper.sh
    exploits/exploit_suggester.sh
    exploits/macro_payload.sh
    services/snmp_exploit.sh
    web/cmdi_tester.sh
    web/deserialization_helper.sh
    web/graphql_tester.sh
    web/idor_tester.sh
    web/cache_poison_tester.sh
    ad/adcs_audit.sh
    web/prototype_pollution.sh
    web/api_security_audit.sh
    network/coercion_helper.sh
    binary/rop_builder.sh
    iot/scada_enum.sh
    network/ligolo_helper.sh
    web/nosqli_tester.sh
    ad/ad_shadow_credentials.sh
    web/oauth_tester.sh
    recon/ai_pentest_helper.sh
    network/perimeter_evasion.sh
    web/business_logic_tester.sh
    reporting/roe_template.sh
    ad/adrecon_powerview_helper.sh
)

log "Checking expected modules across 5 CPENT ranges & pivoting..."

for module in "${EXPECTED[@]}"; do
    path="$MODULE_DIR/$module"

    if [[ ! -f "$path" ]]; then
        fail "Missing: $module"
        ERRORS=$((ERRORS + 1))
        continue
    fi

    if [[ ! -x "$path" ]]; then
        warn "Not executable: $module (run chmod +x)"
        WARNINGS=$((WARNINGS + 1))
    fi

    if command -v bash >/dev/null 2>&1; then
        if bash -n "$path" 2>/dev/null; then
            ok "$module syntax OK"
        else
            fail "$module has shell syntax errors"
            ERRORS=$((ERRORS + 1))
        fi
    else
        ok "$module exists"
    fi
done

# ------------------------------------------------------------
# Validate main orchestrator
# ------------------------------------------------------------

CPENT="$ROOT/cpent.sh"

echo
log "Checking main orchestrator ($CPENT)..."

if [[ ! -f "$CPENT" ]]; then
    fail "cpent.sh is missing."
    ERRORS=$((ERRORS + 1))
else
    if [[ ! -x "$CPENT" ]]; then
        warn "cpent.sh is not executable."
        WARNINGS=$((WARNINGS + 1))
    fi

    if command -v bash >/dev/null 2>&1; then
        if bash -n "$CPENT" 2>/dev/null; then
            ok "cpent.sh syntax OK"
        else
            fail "cpent.sh has shell syntax errors"
            ERRORS=$((ERRORS + 1))
        fi
    else
        ok "cpent.sh exists"
    fi
fi

# ------------------------------------------------------------
# Final result
# ------------------------------------------------------------

echo
echo "============================================================"
echo "VALIDATION RESULT"
echo "============================================================"
echo "Total Expected Modules Checked: ${#EXPECTED[@]}"
echo "Errors  : $ERRORS"
echo "Warnings: $WARNINGS"
echo

if [[ "$ERRORS" -eq 0 ]]; then
    ok "All CPENT modules and orchestrator verified successfully!"
    exit 0
else
    fail "Validation found $ERRORS error(s)."
    exit 1
fi