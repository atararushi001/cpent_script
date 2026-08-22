#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Proof & Evidence Collector
#
# Usage:
#   ./proof_collector.sh <TARGET_IP> <OUTPUT_DIR> [LOOT_DIR]
#
# Collects proof.txt / local.txt, terminal screenshots,
# and packages everything into a timestamped exam ZIP.
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

TARGET_IP="${1:-}"
OUT_DIR="${2:-}"
LOOT_DIR="${3:-}"

if [[ -z "$TARGET_IP" || -z "$OUT_DIR" ]]; then
    echo "Usage: $0 <TARGET_IP> <SCAN_OUTPUT_DIR> [LOOT_DIR]"
    echo "  Example: $0 192.168.1.100 ./output/192.168.1.100"
    exit 1
fi

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }
hit()  { echo -e "${RED}[!!!]${NC} $1"; }

TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
PROOF_DIR="${OUT_DIR}/PROOF_${TIMESTAMP}"
ZIP_NAME="CPENT_PROOF_${TARGET_IP//./_}_${TIMESTAMP}.zip"

mkdir -p "$PROOF_DIR"

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║         PROOF & EVIDENCE COLLECTOR                      ║"
echo "║         CPENT Exam Submission Package Builder           ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Target    : $TARGET_IP"
echo "Output Dir: $OUT_DIR"
echo "Proof Dir : $PROOF_DIR"
echo

# ─────────────────────────────────────────────
# Collect all scan output files
# ─────────────────────────────────────────────
info "Collecting scan output files..."

if [[ -d "$OUT_DIR" ]]; then
    cp -r "$OUT_DIR"/* "$PROOF_DIR/" 2>/dev/null || true
    ok "Copied scan output"
fi

if [[ -n "$LOOT_DIR" && -d "$LOOT_DIR" ]]; then
    mkdir -p "$PROOF_DIR/loot"
    cp -r "$LOOT_DIR"/* "$PROOF_DIR/loot/" 2>/dev/null || true
    ok "Copied loot directory"
fi

# ─────────────────────────────────────────────
# Search for proof flags
# ─────────────────────────────────────────────
info "Searching for proof files in scan output..."
echo

PROOF_FOUND=false

# Common proof file locations in scan outputs
for PROOF_FILE in proof.txt local.txt flag.txt root.txt user.txt; do
    FOUND=$(find "$PROOF_DIR" -name "$PROOF_FILE" -type f 2>/dev/null | head -n 5)
    if [[ -n "$FOUND" ]]; then
        hit "FLAG FILE FOUND: $PROOF_FILE"
        while IFS= read -r f; do
            hit "  Path: $f"
            echo "  Contents:"
            cat "$f" | head -n 5
            echo
            PROOF_FOUND=true
        done <<< "$FOUND"
    fi
done

if [[ "$PROOF_FOUND" == false ]]; then
    warn "No proof files found in scan output yet."
    warn "Once you have a shell, run:"
    echo "  find / -name proof.txt -o -name local.txt 2>/dev/null"
    echo "  cat /root/proof.txt"
    echo "  type C:\\Users\\Administrator\\Desktop\\proof.txt"
fi

# ─────────────────────────────────────────────
# Build proof submission document
# ─────────────────────────────────────────────
info "Building PROOF_SUBMISSION.md..."

SUBMISSION_FILE="$PROOF_DIR/PROOF_SUBMISSION.md"
cat > "$SUBMISSION_FILE" << EOF
# CPENT Exam Proof Submission
**Target IP:** \`$TARGET_IP\`
**Date/Time:** $(date)
**Assessor:** $(whoami)@$(hostname)

---

## Proof of Exploitation

### Proof Flag(s)
\`\`\`
[PASTE CONTENTS OF proof.txt / local.txt HERE]
\`\`\`

### Whoami / ID Output
\`\`\`
[PASTE OUTPUT OF: id && whoami && hostname && ipconfig/ifconfig]
\`\`\`

### Screenshot Evidence
$(ls "$PROOF_DIR"/*.png 2>/dev/null | while read -r f; do echo "- $(basename "$f")"; done)

---

## Attack Chain Summary
1. Initial Reconnaissance: Nmap scan discovered ports: [FILL IN]
2. Service Exploitation: [FILL IN - what vulnerability/CVE was used]
3. Initial Access: [FILL IN - shell type, user obtained]
4. Privilege Escalation: [FILL IN - technique used]
5. Proof Flag Location: [FILL IN - path to proof.txt]

---

## Evidence Files Included
$(ls "$PROOF_DIR/" 2>/dev/null | head -n 30)
EOF

ok "Submission document: $SUBMISSION_FILE"
echo

# ─────────────────────────────────────────────
# Terminal logger — capture current session
# ─────────────────────────────────────────────
info "Starting terminal capture for evidence logging..."
echo "  Commands run will be logged to: $PROOF_DIR/terminal_log.txt"
echo
info "Run these commands on your SHELL to capture evidence:"
echo
echo -e "${GREEN}[LINUX TARGET - Run after getting shell]:${NC}"
echo "  id && whoami && hostname && ip addr"
echo "  cat /root/proof.txt 2>/dev/null || cat /home/*/proof.txt 2>/dev/null"
echo "  cat /root/local.txt 2>/dev/null"
echo "  uname -a && cat /etc/os-release"
echo "  # Take screenshot: scrot or import -window root screenshot.png"
echo
echo -e "${GREEN}[WINDOWS TARGET - Run in shell]:${NC}"
echo "  whoami && whoami /groups && ipconfig /all && hostname"
echo "  type C:\\Users\\Administrator\\Desktop\\proof.txt 2>NUL"
echo "  type C:\\Users\\*\\Desktop\\proof.txt 2>NUL"
echo "  type C:\\Users\\*\\Desktop\\local.txt 2>NUL"
echo
echo -e "${GREEN}[CAPTURE TO FILE - Append to proof log]:${NC}"
echo "  { id; whoami; hostname; ip addr; cat /root/proof.txt; } | tee -a $PROOF_DIR/shell_evidence.txt"
echo

# ─────────────────────────────────────────────
# Screenshot helper
# ─────────────────────────────────────────────
info "Taking Kali desktop screenshot (if display available)..."
SCREENSHOT_FILE="$PROOF_DIR/kali_screenshot_${TIMESTAMP}.png"
if command -v scrot >/dev/null 2>&1 && [[ -n "${DISPLAY:-}" ]]; then
    scrot "$SCREENSHOT_FILE" 2>/dev/null && ok "Screenshot: $SCREENSHOT_FILE"
elif command -v import >/dev/null 2>&1 && [[ -n "${DISPLAY:-}" ]]; then
    import -window root "$SCREENSHOT_FILE" 2>/dev/null && ok "Screenshot: $SCREENSHOT_FILE"
else
    warn "No display found. Take manual screenshot and save to: $PROOF_DIR/"
fi

# ─────────────────────────────────────────────
# Package everything into ZIP
# ─────────────────────────────────────────────
info "Packaging into submission ZIP..."
ZIP_PATH="$(dirname "$OUT_DIR")/$ZIP_NAME"

if command -v zip >/dev/null 2>&1; then
    (cd "$(dirname "$PROOF_DIR")" && zip -r "$ZIP_PATH" "$(basename "$PROOF_DIR")/" 2>/dev/null)
    ok "Submission ZIP: $ZIP_PATH"
    echo "  Size: $(du -sh "$ZIP_PATH" 2>/dev/null | cut -f1)"
else
    warn "zip not installed. Archive manually:"
    echo "  tar czf ${ZIP_PATH%.zip}.tar.gz -C $(dirname "$PROOF_DIR") $(basename "$PROOF_DIR")"
fi

# ─────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────
echo
echo "============================================================"
echo "           PROOF COLLECTION SUMMARY"
echo "============================================================"
echo "Target           : $TARGET_IP"
echo "Evidence Directory: $PROOF_DIR"
echo "Submission ZIP   : $ZIP_PATH"
echo "Submission Doc   : $SUBMISSION_FILE"
echo "============================================================"
echo
ok "Next steps:"
echo "  1. Fill in PROOF_SUBMISSION.md with your flag values"
echo "  2. Save terminal output to: $PROOF_DIR/shell_evidence.txt"
echo "  3. Rename and submit: $ZIP_PATH"
echo
warn "CRITICAL: Screenshot MUST show:"
echo "  • id/whoami output showing root or Administrator"
echo "  • contents of proof.txt / local.txt"
echo "  • target IP address visible"
