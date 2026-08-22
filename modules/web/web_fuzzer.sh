#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Smart Web Fuzzer
#
# Usage:
#   ./web_fuzzer.sh <TARGET_URL> [MODE] [OUTPUT_DIR]
#
# Modes:
#   dirs     Directory/file bruteforce (default)
#   vhosts   Virtual host enumeration
#   params   GET/POST parameter fuzzing
#   api      API endpoint discovery
#   all      Run all modes
#
# Example:
#   ./web_fuzzer.sh http://10.10.10.10 all ./fuzz_out
#   ./web_fuzzer.sh http://10.10.10.10 vhosts
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

TARGET_URL="${1:-}"
MODE="${2:-dirs}"
OUT="${3:-/tmp/fuzz_$(date +%s)}"

if [[ -z "$TARGET_URL" ]]; then
    echo "Usage: $0 <TARGET_URL> [dirs|vhosts|params|api|all] [OUTPUT_DIR]"
    exit 1
fi

mkdir -p "$OUT"

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }
hit()  { echo -e "${RED}[!!!]${NC} $1"; }

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║              SMART WEB FUZZER                           ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Target : $TARGET_URL"
echo "Mode   : $MODE"
echo "Output : $OUT"
echo

# ─────────────────────────────────────────────
# Tool selection
# ─────────────────────────────────────────────
HAS_FFUF=$(command -v ffuf >/dev/null 2>&1 && echo "yes" || echo "no")
HAS_GOBUSTER=$(command -v gobuster >/dev/null 2>&1 && echo "yes" || echo "no")
HAS_FEROX=$(command -v feroxbuster >/dev/null 2>&1 && echo "yes" || echo "no")

FUZZ_TOOL="none"
[[ "$HAS_FFUF" == "yes" ]] && FUZZ_TOOL="ffuf"
[[ "$HAS_GOBUSTER" == "yes" && "$FUZZ_TOOL" == "none" ]] && FUZZ_TOOL="gobuster"
[[ "$HAS_FEROX" == "yes" ]] && FUZZ_TOOL="feroxbuster"  # prefer ferox for recursion

info "Fuzzing tool: $FUZZ_TOOL"
[[ "$FUZZ_TOOL" == "none" ]] && warn "No fuzzer found! Install: sudo apt install ffuf gobuster feroxbuster"

# ─────────────────────────────────────────────
# Smart wordlist selection
# ─────────────────────────────────────────────
pick_wordlist() {
    local pref="$1"
    declare -a CANDIDATES

    case "$pref" in
        dirs)
            CANDIDATES=(
                "/usr/share/seclists/Discovery/Web-Content/raft-medium-directories.txt"
                "/usr/share/seclists/Discovery/Web-Content/directory-list-2.3-medium.txt"
                "/usr/share/seclists/Discovery/Web-Content/common.txt"
                "/usr/share/wordlists/dirb/common.txt"
                "/usr/share/wordlists/dirbuster/directory-list-2.3-medium.txt"
            )
            ;;
        files)
            CANDIDATES=(
                "/usr/share/seclists/Discovery/Web-Content/raft-medium-files.txt"
                "/usr/share/seclists/Discovery/Web-Content/common.txt"
            )
            ;;
        api)
            CANDIDATES=(
                "/usr/share/seclists/Discovery/Web-Content/api/api-endpoints.txt"
                "/usr/share/seclists/Discovery/Web-Content/common-api-endpoints-mazen160.txt"
                "/usr/share/seclists/Discovery/Web-Content/raft-medium-words.txt"
            )
            ;;
        vhosts)
            CANDIDATES=(
                "/usr/share/seclists/Discovery/DNS/subdomains-top1million-5000.txt"
                "/usr/share/seclists/Discovery/DNS/bitquark-subdomains-top100000.txt"
                "/usr/share/wordlists/dnsmap.txt"
            )
            ;;
    esac

    for wl in "${CANDIDATES[@]}"; do
        [[ -f "$wl" ]] && echo "$wl" && return
    done

    # Fallback
    echo "/usr/share/wordlists/dirb/common.txt"
}

# ─────────────────────────────────────────────
# Detect CMS for smarter wordlist
# ─────────────────────────────────────────────
detect_cms_quick() {
    local body
    body=$(curl -skL --max-time 8 "$TARGET_URL" 2>/dev/null)
    local extra_wl=""

    if echo "$body" | grep -qi "wp-content"; then
        info "WordPress detected — using WP-specific wordlist"
        extra_wl="/usr/share/seclists/Discovery/Web-Content/CMS/WordPress/wp-plugins.fuzz.txt"
        [[ -f "$extra_wl" ]] && echo "$extra_wl" && return
    elif echo "$body" | grep -qi "joomla"; then
        info "Joomla detected — using Joomla wordlist"
        extra_wl="/usr/share/seclists/Discovery/Web-Content/CMS/joomla.txt"
        [[ -f "$extra_wl" ]] && echo "$extra_wl" && return
    elif echo "$body" | grep -qi "drupal"; then
        info "Drupal detected"
        extra_wl="/usr/share/seclists/Discovery/Web-Content/CMS/drupal.txt"
        [[ -f "$extra_wl" ]] && echo "$extra_wl" && return
    fi
    echo ""
}

# Extract domain from URL
TARGET_DOMAIN=$(echo "$TARGET_URL" | sed 's|https\?://||' | cut -d'/' -f1 | cut -d':' -f1)
TARGET_PORT=$(echo "$TARGET_URL" | grep -oP ':\d+' | tr -d ':' | head -n1)
TARGET_PORT="${TARGET_PORT:-80}"

# ─────────────────────────────────────────────
# DIRS mode
# ─────────────────────────────────────────────
fuzz_dirs() {
    info "=== DIRECTORY / FILE FUZZING ==="
    local WL; WL=$(pick_wordlist "dirs")
    local CMS_WL; CMS_WL=$(detect_cms_quick)
    info "Wordlist: $WL"

    # Extensions to test
    local EXTS="php,html,txt,bak,old,zip,tar,gz,xml,json,js,config,conf,ini,log"

    if [[ "$FUZZ_TOOL" == "feroxbuster" ]]; then
        feroxbuster \
            --url "$TARGET_URL" \
            --wordlist "$WL" \
            --extensions $EXTS \
            --depth 3 \
            --threads 50 \
            --timeout 10 \
            --quiet \
            --output "$OUT/dirs_ferox.txt" 2>/dev/null
        ok "feroxbuster results → $OUT/dirs_ferox.txt"

    elif [[ "$FUZZ_TOOL" == "ffuf" ]]; then
        ffuf -u "${TARGET_URL}/FUZZ" \
            -w "$WL" \
            -t 50 \
            -timeout 10 \
            -mc 200,204,301,302,307,401,403 \
            -o "$OUT/dirs_ffuf.json" \
            -of json \
            -s 2>/dev/null
        # Also fuzz with extensions
        ffuf -u "${TARGET_URL}/FUZZ" \
            -w "$WL" \
            -e ".$EXTS" \
            -t 50 \
            -mc 200,204,301,302,307,401,403 \
            -o "$OUT/dirs_ext_ffuf.json" \
            -of json -s 2>/dev/null
        ok "ffuf results → $OUT/dirs_*.json"

    elif [[ "$FUZZ_TOOL" == "gobuster" ]]; then
        gobuster dir \
            -u "$TARGET_URL" \
            -w "$WL" \
            -x "$EXTS" \
            -t 50 \
            --timeout 10s \
            -o "$OUT/dirs_gobuster.txt" \
            -q 2>/dev/null
        ok "gobuster results → $OUT/dirs_gobuster.txt"
    fi

    # CMS-specific scan
    if [[ -n "$CMS_WL" && -f "$CMS_WL" ]]; then
        info "Running CMS-specific wordlist: $CMS_WL"
        if [[ "$FUZZ_TOOL" == "ffuf" ]]; then
            ffuf -u "${TARGET_URL}/FUZZ" -w "$CMS_WL" \
                -t 30 -mc 200,301,302 -s \
                -o "$OUT/dirs_cms_ffuf.json" -of json 2>/dev/null
        fi
    fi
}

# ─────────────────────────────────────────────
# VHOSTS mode
# ─────────────────────────────────────────────
fuzz_vhosts() {
    info "=== VIRTUAL HOST ENUMERATION ==="
    local WL; WL=$(pick_wordlist "vhosts")
    info "Wordlist: $WL"

    # Get baseline response size (to filter)
    BASELINE_SIZE=$(curl -sk --max-time 5 -o /dev/null -w "%{size_download}" "$TARGET_URL" 2>/dev/null)
    info "Baseline response size: $BASELINE_SIZE bytes (will filter this out)"

    if [[ "$FUZZ_TOOL" == "ffuf" ]]; then
        ffuf -u "$TARGET_URL" \
            -H "Host: FUZZ.${TARGET_DOMAIN}" \
            -w "$WL" \
            -t 50 \
            -fs "$BASELINE_SIZE" \
            -mc 200,204,301,302,307,401,403 \
            -o "$OUT/vhosts_ffuf.json" \
            -of json -s 2>/dev/null
        ok "vhost results → $OUT/vhosts_ffuf.json"

    elif [[ "$FUZZ_TOOL" == "gobuster" ]]; then
        gobuster vhost \
            -u "$TARGET_URL" \
            -w "$WL" \
            -t 50 \
            --append-domain \
            -o "$OUT/vhosts_gobuster.txt" \
            -q 2>/dev/null
        ok "vhost results → $OUT/vhosts_gobuster.txt"
    fi

    info "Tip: Add found vhosts to /etc/hosts:"
    echo "  echo '${TARGET_DOMAIN}   vhost.${TARGET_DOMAIN}' >> /etc/hosts"
}

# ─────────────────────────────────────────────
# PARAMS mode
# ─────────────────────────────────────────────
fuzz_params() {
    info "=== PARAMETER FUZZING ==="
    local PARAM_WL="/usr/share/seclists/Discovery/Web-Content/burp-parameter-names.txt"
    [[ ! -f "$PARAM_WL" ]] && PARAM_WL="/usr/share/seclists/Discovery/Web-Content/raft-medium-words.txt"
    info "Param wordlist: $PARAM_WL"

    if [[ "$FUZZ_TOOL" == "ffuf" ]]; then
        info "GET parameter fuzzing..."
        ffuf -u "${TARGET_URL}?FUZZ=test" \
            -w "$PARAM_WL" \
            -t 50 \
            -mc 200,204,301,302 \
            -o "$OUT/params_get_ffuf.json" \
            -of json -s 2>/dev/null

        info "POST parameter fuzzing..."
        ffuf -u "$TARGET_URL" \
            -X POST \
            -d "FUZZ=test" \
            -w "$PARAM_WL" \
            -t 50 \
            -mc 200,204,301,302 \
            -o "$OUT/params_post_ffuf.json" \
            -of json -s 2>/dev/null
        ok "Param results → $OUT/params_*.json"
    fi
}

# ─────────────────────────────────────────────
# API mode
# ─────────────────────────────────────────────
fuzz_api() {
    info "=== API ENDPOINT DISCOVERY ==="
    local WL; WL=$(pick_wordlist "api")
    info "API wordlist: $WL"

    if [[ "$FUZZ_TOOL" == "ffuf" ]]; then
        # REST API endpoints
        for PREFIX in "" "api" "api/v1" "api/v2" "v1" "v2" "rest"; do
            local BASE="${TARGET_URL}/${PREFIX}"
            ffuf -u "${BASE}/FUZZ" \
                -w "$WL" \
                -t 50 \
                -mc 200,204,201,400,401,403,405 \
                -o "$OUT/api_${PREFIX//\//_}_ffuf.json" \
                -of json -s 2>/dev/null &
        done
        wait
        ok "API fuzzing complete → $OUT/api_*.json"
    fi

    info "Common API paths to check manually:"
    local COMMON_API=(
        "/api/" "/api/v1/" "/api/v2/" "/swagger-ui.html"
        "/api-docs" "/openapi.json" "/swagger.json"
        "/graphql" "/graphiql" "/.well-known/"
        "/actuator" "/actuator/env" "/actuator/beans"
        "/admin/api/" "/internal/api/"
    )
    for path in "${COMMON_API[@]}"; do
        CODE=$(curl -sk --max-time 5 -o /dev/null -w "%{http_code}" "${TARGET_URL}${path}")
        [[ "$CODE" == "200" || "$CODE" == "401" || "$CODE" == "403" ]] && hit "HTTP $CODE : ${TARGET_URL}${path}"
    done
}

# ─────────────────────────────────────────────
# Dispatch
# ─────────────────────────────────────────────
case "${MODE,,}" in
    dirs)   fuzz_dirs ;;
    vhosts) fuzz_vhosts ;;
    params) fuzz_params ;;
    api)    fuzz_api ;;
    all)    fuzz_dirs; fuzz_vhosts; fuzz_params; fuzz_api ;;
    *)      echo "Unknown mode: $MODE"; exit 1 ;;
esac

echo
ok "Web fuzzing complete → $OUT"
info "Parse ffuf JSON results:"
echo "  cat $OUT/*.json | python3 -m json.tool | grep '\"url\"'"
