#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Service Screenshot Automation
#
# Usage:
#   ./web_screenshot.sh <TARGET_DIR_OR_IP_LIST> [OUTPUT_DIR]
#
# Automatically screenshots all HTTP services found in
# nmap output using gowitness or cutycapt.
#
# Example:
#   ./web_screenshot.sh ./output/192.168.1.100 ./screenshots
#   ./web_screenshot.sh ./output ./screenshots  # all targets
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

INPUT="${1:-}"
OUT="${2:-/tmp/screenshots_$(date +%s)}"

if [[ -z "$INPUT" ]]; then
    echo "Usage: $0 <TARGET_DIR_OR_URL_FILE> [OUTPUT_DIR]"
    exit 1
fi

mkdir -p "$OUT"

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║         WEB SERVICE SCREENSHOT AUTOMATION               ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Input  : $INPUT"
echo "Output : $OUT"
echo

# ─────────────────────────────────────────────
# Tool check
# ─────────────────────────────────────────────
TOOL="none"
command -v gowitness   >/dev/null 2>&1 && TOOL="gowitness"
command -v cutycapt    >/dev/null 2>&1 && TOOL="cutycapt"
command -v eyewitness  >/dev/null 2>&1 && TOOL="eyewitness"
command -v chromium    >/dev/null 2>&1 && TOOL="chromium"
command -v google-chrome >/dev/null 2>&1 && TOOL="chrome"

info "Screenshot tool: $TOOL"
if [[ "$TOOL" == "none" ]]; then
    warn "No screenshot tool found. Install one:"
    echo "  gowitness:   go install github.com/sensepost/gowitness@latest"
    echo "  eyewitness:  sudo apt install eyewitness"
    echo "  cutycapt:    sudo apt install cutycapt"
    echo "  chromium:    sudo apt install chromium"
    echo
    warn "Falling back to curl-based title extraction..."
fi

# ─────────────────────────────────────────────
# Build URL list from nmap output
# ─────────────────────────────────────────────
URL_FILE="$OUT/urls.txt"
> "$URL_FILE"

info "Discovering web services from scan output..."

# From a single target directory
if [[ -d "$INPUT" ]]; then
    for NMAP_FILE in $(find "$INPUT" -name "*.txt" -o -name "*.xml" 2>/dev/null); do
        # Extract IPs from directory names
        IP=$(basename "$INPUT")
        [[ "$IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && {
            # Check common web ports from nmap files
            for port in 80 443 8000 8008 8080 8081 8443 8888 3000 5000 9090; do
                if grep -q "$port/open" "$NMAP_FILE" 2>/dev/null; then
                    proto="http"
                    [[ "$port" == "443" || "$port" == "8443" ]] && proto="https"
                    echo "${proto}://${IP}:${port}" >> "$URL_FILE"
                fi
            done
        }
    done
fi

# From all output directories (bulk mode)
for TARGET_DIR in "$INPUT"/*/; do
    [[ -d "$TARGET_DIR" ]] || continue
    IP=$(basename "$TARGET_DIR")
    [[ "$IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue

    for NMAP_FILE in $(find "$TARGET_DIR" -name "*.txt" 2>/dev/null); do
        for port in 80 443 8000 8008 8080 8081 8443 8888 3000 5000 9090; do
            if grep -q "$port/open" "$NMAP_FILE" 2>/dev/null; then
                proto="http"
                [[ "$port" == "443" || "$port" == "8443" ]] && proto="https"
                echo "${proto}://${IP}:${port}" >> "$URL_FILE"
            fi
        done
    done
done

sort -u "$URL_FILE" -o "$URL_FILE"
URL_COUNT=$(wc -l < "$URL_FILE")
ok "Found $URL_COUNT web endpoints → $URL_FILE"
cat "$URL_FILE"
echo

# ─────────────────────────────────────────────
# Take screenshots
# ─────────────────────────────────────────────
if [[ "$URL_COUNT" -gt 0 ]]; then
    info "Taking screenshots..."

    case "$TOOL" in
        gowitness)
            gowitness file \
                -s "$URL_FILE" \
                --destination "$OUT" \
                --timeout 10 \
                2>/dev/null
            ok "gowitness screenshots → $OUT"
            # Generate report
            gowitness report generate --destination "$OUT" 2>/dev/null || true
            ;;

        eyewitness)
            eyewitness \
                --web \
                -f "$URL_FILE" \
                -d "$OUT/eyewitness" \
                --timeout 15 \
                2>/dev/null
            ok "eyewitness report → $OUT/eyewitness/report.html"
            ;;

        cutycapt)
            while IFS= read -r url; do
                SAFE_NAME=$(echo "$url" | sed 's|[/:?]|_|g')
                cutycapt \
                    --url="$url" \
                    --out="$OUT/${SAFE_NAME}.png" \
                    --delay=2000 \
                    2>/dev/null && ok "Screenshot: $url"
            done < "$URL_FILE"
            ;;

        chromium|chrome)
            BROWSER="$TOOL"
            while IFS= read -r url; do
                SAFE_NAME=$(echo "$url" | sed 's|[/:?]|_|g')
                "$BROWSER" \
                    --headless \
                    --no-sandbox \
                    --disable-gpu \
                    --screenshot="$OUT/${SAFE_NAME}.png" \
                    --window-size=1280,800 \
                    "$url" 2>/dev/null && ok "Screenshot: $url"
            done < "$URL_FILE"
            ;;

        none)
            # Fallback: curl title extraction
            TITLES_FILE="$OUT/web_titles.txt"
            {
                echo "Web Service Titles - $(date)"
                echo "================================="
                while IFS= read -r url; do
                    TITLE=$(curl -skL --max-time 8 "$url" 2>/dev/null | \
                        grep -oi '<title>[^<]*</title>' | \
                        sed 's/<[^>]*>//g' | head -n1 | xargs)
                    CODE=$(curl -skL --max-time 8 -o /dev/null -w "%{http_code}" "$url" 2>/dev/null)
                    printf "%-45s  HTTP:%-5s  %s\n" "$url" "$CODE" "${TITLE:-no title}"
                done < "$URL_FILE"
            } | tee "$TITLES_FILE"
            ok "Web titles extracted → $TITLES_FILE"
            ;;
    esac

    # Count screenshots
    PNG_COUNT=$(find "$OUT" -name "*.png" 2>/dev/null | wc -l)
    ok "Total screenshots: $PNG_COUNT"
fi

echo
ok "Screenshot automation complete → $OUT"
info "Install gowitness for best results: go install github.com/sensepost/gowitness@latest"
