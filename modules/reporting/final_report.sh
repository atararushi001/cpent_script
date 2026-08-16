#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Final Assessment Report
#
# Usage:
#   ./final_report.sh <TARGET_DIRECTORY>
#
# Consolidates collected evidence and findings.
# Does not perform exploitation.
# ============================================================

set -u
set -o pipefail

TARGET_DIR="${1:-}"

if [[ -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET_DIRECTORY>"
    exit 1
fi

OUT="$TARGET_DIR/reports/final"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

REPORT="$OUT/CPENT_ASSESSMENT_REPORT.md"

log "Building final assessment report..."

{
cat <<EOF
# CPENT Assessment Report

**Target:** $(basename "$TARGET_DIR")
**Generated:** $(date)

> This report consolidates enumeration and assessment evidence.
> Scanner findings require manual validation before being reported
> as confirmed vulnerabilities.

---

## 1. Executive Summary

### Scope
- Target directory: $TARGET_DIR
- Assessment date: $(date)

### Overall Assessment
Review the findings and validation queue below and replace this
section with the final manually validated assessment summary.

---

## 2. Attack Surface

EOF

if [[ -f "$TARGET_DIR/host/01_recon/service_inventory.txt" ]]; then
    echo '### Services'
    echo '```text'
    cat "$TARGET_DIR/host/01_recon/service_inventory.txt"
    echo '```'
fi

if [[ -f "$TARGET_DIR/reports/vulnerability_triage/cves.txt" ]]; then
    echo
    echo '### CVE References'
    cat "$TARGET_DIR/reports/vulnerability_triage/cves.txt"
fi

echo
echo '## 3. Web Assessment'
echo

if [[ -f "$TARGET_DIR/web/18_report/WEB_ASSESSMENT_REPORT.txt" ]]; then
    echo '```text'
    cat "$TARGET_DIR/web/18_report/WEB_ASSESSMENT_REPORT.txt"
    echo '```'
else
    echo 'No consolidated web report found.'
fi

echo
echo '## 4. SMB Assessment'
echo

if [[ -f "$TARGET_DIR/smb/01_enum/SMB_ENUM_SUMMARY.txt" ]]; then
    echo '```text'
    cat "$TARGET_DIR/smb/01_enum/SMB_ENUM_SUMMARY.txt"
    echo '```'
else
    echo 'No SMB report found.'
fi

echo
echo '## 5. Linux Assessment'
echo

for f in \
    "$TARGET_DIR/linux/01_enum/LINUX_ENUM_SUMMARY.txt" \
    "$TARGET_DIR/linux/02_privesc/LINUX_PRIVESC_SUMMARY.txt"
do
    if [[ -f "$f" ]]; then
        echo '```text'
        cat "$f"
        echo '```'
        echo
    fi
done

echo
echo '## 6. Windows Assessment'
echo

for f in \
    "$TARGET_DIR/windows/01_enum/WINDOWS_ENUM_SUMMARY.txt" \
    "$TARGET_DIR/windows/02_privesc/WINDOWS_PRIVESC_SUMMARY.txt"
do
    if [[ -f "$f" ]]; then
        echo '```text'
        cat "$f"
        echo '```'
        echo
    fi
done

echo
echo '## 7. Active Directory Assessment'
echo

for f in \
    "$TARGET_DIR/ad/01_recon/AD_RECON_SUMMARY.txt" \
    "$TARGET_DIR/ad/02_users_groups/AD_USERS_GROUPS_SUMMARY.txt" \
    "$TARGET_DIR/ad/03_attack_surface/AD_ATTACK_SURFACE_SUMMARY.txt"
do
    if [[ -f "$f" ]]; then
        echo '```text'
        cat "$f"
        echo '```'
        echo
    fi
done

echo
echo '## 8. Internal Network Assessment'
echo

for f in \
    "$TARGET_DIR/network/route_enum/ROUTE_ENUM_SUMMARY.txt" \
    "$TARGET_DIR/network/internal_discovery/INTERNAL_DISCOVERY_SUMMARY.txt" \
    "$TARGET_DIR/network/internal_services/INTERNAL_SERVICE_SUMMARY.txt"
do
    if [[ -f "$f" ]]; then
        echo '```text'
        cat "$f"
        echo '```'
        echo
    fi
done

echo
echo '## 9. Credentials / Hashes'
echo

for f in \
    "$TARGET_DIR/credentials/CREDENTIAL_DISCOVERY_SUMMARY.txt" \
    "$TARGET_DIR/credentials/HASH_IDENTIFY_SUMMARY.txt"
do
    if [[ -f "$f" ]]; then
        echo '```text'
        cat "$f"
        echo '```'
        echo
    fi
done

echo
echo '## 10. Vulnerability Validation Queue'
echo

if [[ -f "$TARGET_DIR/reports/vulnerability_triage/validation_queue.txt" ]]; then
    cat "$TARGET_DIR/reports/vulnerability_triage/validation_queue.txt"
else
    echo 'No vulnerability validation queue found.'
fi

echo
echo '## 11. Confirmed Findings'
echo
echo '| ID | Finding | Asset | Severity | Status |'
echo '|---|---|---|---|---|'
echo '| F-001 | Replace with manually validated finding | - | - | Draft |'

echo
echo '## 12. Evidence'
echo
echo 'Record the evidence file, screenshot, request/response, command,
timestamp, and affected asset for every confirmed finding.'

echo
echo '## 13. Remediation'
echo
echo 'Document remediation for each confirmed finding based on the
specific affected technology and configuration.'

echo
echo '## 14. Appendix - Collected Files'
echo
echo '```text'
find "$TARGET_DIR" -type f -printf '%P\n' 2>/dev/null | sort
echo '```'

} > "$REPORT"

# Optional plain-text copy
sed 's/^#* //' "$REPORT" > "$OUT/CPENT_ASSESSMENT_REPORT.txt"

ok "Final assessment report created."
ok "Markdown: $REPORT"
ok "Text: $OUT/CPENT_ASSESSMENT_REPORT.txt"