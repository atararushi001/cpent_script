#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Credential / Authentication Exposure Audit
#
# Usage:
#   ./credential_audit.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Passive/read-only audit of already-collected results.
# No credential guessing, spraying, or brute forcing.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

OUT_DIR="$TARGET_DIR/41_credential_audit"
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
echo "          CREDENTIAL / AUTHENTICATION EXPOSURE AUDIT"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Input : $TARGET_DIR"
echo "Output: $OUT_DIR"
echo

# ------------------------------------------------------------
# Collect authentication-related indicators
# ------------------------------------------------------------

log "Searching collected results for authentication indicators..."

AUTH_RESULTS="$OUT_DIR/authentication_indicators.txt"

{
    echo "============================================================"
    echo "AUTHENTICATION INDICATORS"
    echo "============================================================"

    grep -RniE \
        'anonymous|unauthenticated|authentication|authorization|access denied|login failed|NOAUTH|WRONGPASS|guest|NTLM|Negotiate|Basic realm|Digest|Kerberos|LDAP|SMB signing|signing: disabled|FTP.*230|LDAP.*bind|empty password|password authentication failed' \
        "$TARGET_DIR" \
        --include='*.txt' \
        --exclude-dir='41_credential_audit' \
        2>/dev/null |
        head -n 500 || true

} > "$AUTH_RESULTS"

# ------------------------------------------------------------
# Identify potentially exposed secrets in collected text.
# Only report patterns; do not extract or print full secrets.
# ------------------------------------------------------------

log "Checking for possible secret-like patterns..."

SECRET_RESULTS="$OUT_DIR/secret_pattern_warnings.txt"

{
    echo "============================================================"
    echo "POSSIBLE SECRET PATTERN WARNINGS"
    echo "============================================================"
    echo
    echo "Only filenames/locations and redacted pattern indicators"
    echo "are reported. Full secret values are intentionally omitted."
    echo

    grep -RniE \
        'password[[:space:]]*[:=]|passwd[[:space:]]*[:=]|api[_-]?key[[:space:]]*[:=]|secret[[:space:]]*[:=]|token[[:space:]]*[:=]|private[_-]?key' \
        "$TARGET_DIR" \
        --include='*.txt' \
        --exclude-dir='41_credential_audit' \
        2>/dev/null |
        sed -E 's/([Pp]assword|[Pp]asswd|[Aa]pi[_-]?[Kk]ey|[Ss]ecret|[Tt]oken|[Pp]rivate[_-]?[Kk]ey)([[:space:]]*[:=][[:space:]]*).*/\1\2[REDACTED]/' |
        head -n 300 || true

} > "$SECRET_RESULTS"

# ------------------------------------------------------------
# Build a simple exposure checklist
# ------------------------------------------------------------

log "Building authentication exposure checklist..."

CHECKLIST="$OUT_DIR/exposure_checklist.txt"

{
    echo "============================================================"
    echo "AUTHENTICATION EXPOSURE CHECKLIST"
    echo "============================================================"

    echo
    echo "[SMB]"
    if grep -RqiE \
        'anonymous|guest|signing.*disabled|SMBv1' \
        "$TARGET_DIR" \
        --include='*.txt' \
        --exclude-dir='41_credential_audit' \
        2>/dev/null; then
        echo "Potential SMB authentication/security finding present."
    else
        echo "No matching indicator found."
    fi

    echo
    echo "[FTP]"
    if grep -RqiE \
        'anonymous.*(230|login|accepted)|230 .*anonymous' \
        "$TARGET_DIR" \
        --include='*.txt' \
        --exclude-dir='41_credential_audit' \
        2>/dev/null; then
        echo "Potential anonymous FTP access indicator present."
    else
        echo "No matching indicator found."
    fi

    echo
    echo "[LDAP]"
    if grep -RqiE \
        'anonymous bind|anonymous.*LDAP|unauthenticated.*LDAP' \
        "$TARGET_DIR" \
        --include='*.txt' \
        --exclude-dir='41_credential_audit' \
        2>/dev/null; then
        echo "Potential anonymous LDAP access indicator present."
    else
        echo "No matching indicator found."
    fi

    echo
    echo "[Redis]"
    if grep -RqiE \
        'PONG|NOAUTH|WRONGPASS' \
        "$TARGET_DIR" \
        --include='*.txt' \
        --exclude-dir='41_credential_audit' \
        2>/dev/null; then
        echo "Redis authentication state requires manual validation."
    else
        echo "No matching indicator found."
    fi

    echo
    echo "[HTTP]"
    if grep -RqiE \
        'WWW-Authenticate:|Authorization: Basic|Authorization: Bearer' \
        "$TARGET_DIR" \
        --include='*.txt' \
        --exclude-dir='41_credential_audit' \
        2>/dev/null; then
        echo "HTTP authentication scheme indicator present."
    else
        echo "No matching indicator found."
    fi

    echo
    echo "[Databases]"
    if grep -RqiE \
        'Access denied|Login failed|authentication failed|FATAL:' \
        "$TARGET_DIR" \
        --include='*.txt' \
        --exclude-dir='41_credential_audit' \
        2>/dev/null; then
        echo "Database authentication indicators present."
    else
        echo "No matching indicator found."
    fi

} > "$CHECKLIST"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$OUT_DIR/CREDENTIAL_AUDIT_SUMMARY.txt"

{
    echo "============================================================"
    echo "          CREDENTIAL / AUTHENTICATION AUDIT SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "This module analyzes collected evidence only."
    echo "It does not attempt passwords or credentials."
    echo

    echo "Authentication indicators:"
    cat "$AUTH_RESULTS"

    echo
    echo "Exposure checklist:"
    cat "$CHECKLIST"

    echo
    echo "Possible secret-pattern locations:"
    cat "$SECRET_RESULTS"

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

ok "Credential/authentication exposure audit completed."
ok "Results saved to: $OUT_DIR"

echo