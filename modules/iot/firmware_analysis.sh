#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Firmware Analysis Helper
#
# Usage:
#   ./firmware_analysis.sh <FIRMWARE_FILE> [OUTPUT_DIR]
#
# Extracts firmware, searches for credentials/keys/secrets,
# analyzes filesystem permissions, and provides emulation hints.
# Authorized lab/assessment environments only.
# ============================================================

set -u
set -o pipefail

FW="${1:-}"
OUT="${2:-./firmware_analysis}"

if [[ -z "$FW" ]]; then
    echo "Usage: $0 <FIRMWARE_FILE> [OUTPUT_DIR]"
    echo "Example: $0 firmware.bin ./fw_output"
    exit 1
fi

if [[ ! -f "$FW" ]]; then
    echo "[-] File not found: $FW"
    exit 1
fi

mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; RED='\033[0;31m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){  echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

echo -e "${CYAN}"
echo "============================================================"
echo "               FIRMWARE ANALYSIS"
echo "============================================================"
echo -e "${NC}"
echo "Firmware: $FW"
echo "Output:   $OUT"
echo

# ------------------------------------------------------------
# File identification
# ------------------------------------------------------------

log "Identifying firmware file..."

{
    echo "=== FILE IDENTIFICATION ==="
    echo "File: $FW"
    echo "Size: $(stat --printf='%s' "$FW" 2>/dev/null || wc -c < "$FW") bytes"
    echo "Type: $(file "$FW" 2>/dev/null || echo 'unknown')"
    echo
    echo "MD5:  $(md5sum "$FW" 2>/dev/null | awk '{print $1}' || echo 'N/A')"
    echo "SHA1: $(sha1sum "$FW" 2>/dev/null | awk '{print $1}' || echo 'N/A')"
} > "$OUT/01_identification.txt" 2>&1

ok "Identification saved."

# ------------------------------------------------------------
# Binwalk analysis & extraction
# ------------------------------------------------------------

log "Running binwalk analysis..."

if command -v binwalk >/dev/null 2>&1; then
    binwalk "$FW" > "$OUT/02_binwalk_scan.txt" 2>&1
    ok "Binwalk scan saved."

    log "Extracting firmware filesystem..."
    binwalk -e -C "$OUT/extracted" "$FW" > "$OUT/03_binwalk_extract.txt" 2>&1
    ok "Extraction completed."

    EXTRACTED_DIR=$(find "$OUT/extracted" -maxdepth 2 -type d -name "squashfs-root" 2>/dev/null | head -1)
    if [[ -z "$EXTRACTED_DIR" ]]; then
        EXTRACTED_DIR=$(find "$OUT/extracted" -maxdepth 2 -type d 2>/dev/null | tail -1)
    fi
else
    warn "binwalk not installed — skipping extraction."
    echo "Install: pip install binwalk  OR  apt install binwalk"
    EXTRACTED_DIR=""
fi

# ------------------------------------------------------------
# Strings analysis
# ------------------------------------------------------------

log "Extracting interesting strings..."

{
    echo "=== CREDENTIAL / SECRET STRINGS ==="
    echo
    strings "$FW" 2>/dev/null | grep -iE \
        'password|passwd|admin|root|api_key|api.key|apikey|token|secret|private|ssh-rsa|BEGIN.*KEY|telnet|ftp|http|https|mysql|default' \
        | sort -u | head -500
} > "$OUT/04_strings_secrets.txt" 2>&1

{
    echo "=== URL / ENDPOINT STRINGS ==="
    echo
    strings "$FW" 2>/dev/null | grep -iE \
        'http://|https://|ftp://|/api/|/cgi-bin/|/admin|\.php|\.asp|\.cgi|\.sh' \
        | sort -u | head -200
} > "$OUT/05_strings_urls.txt" 2>&1

{
    echo "=== IP ADDRESS / NETWORK STRINGS ==="
    echo
    strings "$FW" 2>/dev/null | grep -oE \
        '([0-9]{1,3}\.){3}[0-9]{1,3}' \
        | sort -u | head -100
} > "$OUT/06_strings_ips.txt" 2>&1

ok "String analysis saved."

# ------------------------------------------------------------
# Filesystem analysis (if extracted)
# ------------------------------------------------------------

if [[ -n "$EXTRACTED_DIR" && -d "$EXTRACTED_DIR" ]]; then
    log "Analyzing extracted filesystem..."

    # Credential files
    {
        echo "=== CREDENTIAL FILES ==="
        echo

        for f in etc/passwd etc/shadow etc/hosts etc/resolv.conf \
                 etc/config etc/default etc/inittab; do
            if [[ -f "$EXTRACTED_DIR/$f" ]]; then
                echo "--- $f ---"
                cat "$EXTRACTED_DIR/$f"
                echo
            fi
        done
    } > "$OUT/07_fs_credential_files.txt" 2>&1

    # Configuration files with secrets
    {
        echo "=== CONFIG FILES WITH POTENTIAL SECRETS ==="
        echo
        find "$EXTRACTED_DIR" \
            \( -name "*.conf" -o -name "*.cfg" -o -name "*.ini" -o -name "*.json" \
               -o -name "*.xml" -o -name "*.yaml" -o -name "*.yml" -o -name "*.env" \
               -o -name "*.properties" \) \
            -type f 2>/dev/null | while read -r f; do
            if grep -qiE 'password|passwd|secret|key|token|api' "$f" 2>/dev/null; then
                echo "--- $f ---"
                grep -inE 'password|passwd|secret|key|token|api' "$f" 2>/dev/null | head -20
                echo
            fi
        done
    } > "$OUT/08_fs_config_secrets.txt" 2>&1

    # SSH keys
    {
        echo "=== SSH KEYS ==="
        echo
        find "$EXTRACTED_DIR" \
            \( -name "id_rsa" -o -name "id_dsa" -o -name "id_ecdsa" \
               -o -name "id_ed25519" -o -name "authorized_keys" \
               -o -name "*.pem" -o -name "*.key" \) \
            -type f 2>/dev/null | while read -r f; do
            echo "--- $f ---"
            head -5 "$f"
            echo "..."
            echo
        done
    } > "$OUT/09_fs_ssh_keys.txt" 2>&1

    # SUID/SGID binaries
    {
        echo "=== SUID/SGID BINARIES ==="
        echo
        find "$EXTRACTED_DIR" -type f \( -perm -4000 -o -perm -2000 \) -ls 2>/dev/null
    } > "$OUT/10_fs_suid_sgid.txt" 2>&1

    # Web server files
    {
        echo "=== WEB FILES ==="
        echo
        find "$EXTRACTED_DIR" \
            \( -name "*.php" -o -name "*.cgi" -o -name "*.asp" -o -name "*.lua" \) \
            -type f 2>/dev/null | head -50
        echo
        echo "--- CGI scripts with potential command injection ---"
        find "$EXTRACTED_DIR" -name "*.cgi" -type f 2>/dev/null | while read -r f; do
            if grep -lE 'system\(|exec\(|popen\(|os\.system|subprocess' "$f" 2>/dev/null; then
                echo "  POTENTIAL CMD INJECTION: $f"
            fi
        done
    } > "$OUT/11_fs_web_files.txt" 2>&1

    ok "Filesystem analysis saved."
else
    warn "No extracted filesystem found — skipping filesystem analysis."
fi

# ------------------------------------------------------------
# Emulation reference
# ------------------------------------------------------------

{
    echo "=== FIRMWARE BINARY EMULATION REFERENCE ==="
    echo
    echo "To emulate extracted binaries:"
    echo
    echo "  ARM:   qemu-arm -L squashfs-root ./squashfs-root/usr/bin/<binary>"
    echo "  MIPS:  qemu-mips -L squashfs-root ./squashfs-root/usr/bin/<binary>"
    echo "  MIPSEL: qemu-mipsel -L squashfs-root ./squashfs-root/usr/bin/<binary>"
    echo
    echo "Full system emulation (MIPS):"
    echo "  qemu-system-mipsel -M malta -kernel vmlinux -hda rootfs.ext2 \\"
    echo "    -append 'root=/dev/sda rw' -nographic -net nic -net user"
    echo
    echo "firmwalker (automated analysis):"
    echo "  ./firmwalker.sh squashfs-root/ output.txt"
    echo
    echo "Firmware mod kit:"
    echo "  ./extract-firmware.sh firmware.bin"
    echo "  # modify files"
    echo "  ./build-firmware.sh firmware.bin"
} > "$OUT/12_emulation_reference.txt"

ok "Emulation reference saved."

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

{
    echo "============================================================"
    echo "            FIRMWARE ANALYSIS SUMMARY"
    echo "============================================================"
    echo "Firmware: $FW"
    echo "Date: $(date)"
    echo
    echo "Key findings to check:"
    echo

    if [[ -s "$OUT/04_strings_secrets.txt" ]]; then
        CRED_COUNT=$(wc -l < "$OUT/04_strings_secrets.txt" 2>/dev/null || echo 0)
        echo "  Credential/secret strings found: ~$CRED_COUNT lines"
    fi

    if [[ -s "$OUT/07_fs_credential_files.txt" ]]; then
        echo "  Credential files extracted (passwd/shadow/config)"
    fi

    if [[ -s "$OUT/09_fs_ssh_keys.txt" ]]; then
        KEY_COUNT=$(grep -c "^---" "$OUT/09_fs_ssh_keys.txt" 2>/dev/null || echo 0)
        [[ "$KEY_COUNT" -gt 0 ]] && echo "  SSH keys found: $KEY_COUNT"
    fi

    echo
    echo "NEXT STEPS:"
    echo "  1. Crack extracted password hashes"
    echo "  2. Try extracted credentials on device services"
    echo "  3. Look for command injection in CGI/web scripts"
    echo "  4. Check hardcoded API keys and tokens"
    echo "  5. Emulate binaries for dynamic analysis"
    echo "  6. Pivot from IoT device into the network"
    echo
    echo "Collected files:"
    find "$OUT" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    echo "============================================================"
} > "$OUT/FIRMWARE_ANALYSIS_SUMMARY.txt"

ok "Firmware analysis completed."
ok "Results: $OUT"
