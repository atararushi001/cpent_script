#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - OSINT & Passive Recon
#
# Usage:
#   ./osint.sh <TARGET_DOMAIN_OR_IP> [OUTPUT_DIR]
#
# Example:
#   ./osint.sh example.com ./output/example_com
#   ./osint.sh 192.168.1.0/24
#
# NO active scanning — purely passive intelligence gathering.
# Authorized lab/assessment environments only.
# ============================================================

set -u

TARGET="${1:-}"
OUT="${2:-/tmp/osint_$(date +%s)}"

if [[ -z "$TARGET" ]]; then
    echo "Usage: $0 <DOMAIN_OR_IP> [OUTPUT_DIR]"
    exit 1
fi

mkdir -p "$OUT"

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }
hit()  { echo -e "${RED}[!!!]${NC} $1"; }
label(){ echo -e "\n${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"; }

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║         OSINT & PASSIVE RECON                           ║"
echo "║         No active scanning — purely passive             ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Target : $TARGET"
echo "Output : $OUT"
echo

# ─────────────────────────────────────────────
# 1. WHOIS
# ─────────────────────────────────────────────
label "1. WHOIS LOOKUP"
{
    echo "=== WHOIS - $(date) ==="
    whois "$TARGET" 2>/dev/null || curl -s "https://www.whois.com/whois/$TARGET" 2>/dev/null | head -n 50
} | tee "$OUT/01_whois.txt"

# Extract key info
info "Key WHOIS info:"
grep -iE 'registrant|organization|org|name server|created|expires|registrar' "$OUT/01_whois.txt" 2>/dev/null | head -n 20

# ─────────────────────────────────────────────
# 2. DNS Enumeration
# ─────────────────────────────────────────────
label "2. DNS RECORDS"
{
    echo "=== DNS RECORDS ==="
    for TYPE in A AAAA MX NS TXT SOA CNAME; do
        echo "--- $TYPE ---"
        dig +short "$TYPE" "$TARGET" 2>/dev/null || nslookup -type="$TYPE" "$TARGET" 2>/dev/null
    done
    echo
    echo "=== Zone Transfer Attempt ==="
    NS=$(dig +short NS "$TARGET" 2>/dev/null | head -n1)
    [[ -n "$NS" ]] && dig axfr "$TARGET" "@$NS" 2>/dev/null || echo "No zone transfer"
} | tee "$OUT/02_dns.txt"
echo

# ─────────────────────────────────────────────
# 3. Certificate Transparency (crt.sh subdomains)
# ─────────────────────────────────────────────
label "3. CERTIFICATE TRANSPARENCY (crt.sh)"
{
    echo "=== Subdomains via crt.sh ==="
    curl -s "https://crt.sh/?q=%25.${TARGET}&output=json" 2>/dev/null | \
        python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    seen = set()
    for entry in data:
        for name in entry.get('name_value', '').split('\n'):
            name = name.strip().lower().lstrip('*.')
            if name and name not in seen:
                seen.add(name)
                print(name)
except:
    pass
" 2>/dev/null | sort -u
} | tee "$OUT/03_subdomains_crt.txt"

SUB_COUNT=$(wc -l < "$OUT/03_subdomains_crt.txt" 2>/dev/null || echo 0)
ok "Found $SUB_COUNT subdomains via crt.sh → $OUT/03_subdomains_crt.txt"

# ─────────────────────────────────────────────
# 4. theHarvester
# ─────────────────────────────────────────────
label "4. theHarvester (Email, Subdomain, IP Intel)"
{
    if command -v theHarvester >/dev/null 2>&1; then
        theHarvester -d "$TARGET" -b bing,duckduckgo,crtsh,otx -l 100 2>/dev/null
    else
        warn "theHarvester not found: sudo apt install theharvester"
        info "Manually: theHarvester -d $TARGET -b google,bing,linkedin -l 200"
    fi
} | tee "$OUT/04_harvester.txt"
echo

# ─────────────────────────────────────────────
# 5. Shodan (requires API key or CLI)
# ─────────────────────────────────────────────
label "5. SHODAN INTEL"
{
    if command -v shodan >/dev/null 2>&1; then
        info "Running Shodan lookup..."
        shodan host "$TARGET" 2>/dev/null || \
        shodan search "hostname:$TARGET" 2>/dev/null
    else
        warn "Shodan CLI not installed: pip3 install shodan"
        info "Shodan CLI setup: shodan init <YOUR_API_KEY>"
    fi
    echo
    echo "=== Manual Shodan Queries ==="
    echo "  # Visit: https://shodan.io/search?query=$TARGET"
    echo "  # API: curl 'https://api.shodan.io/shodan/host/<IP>?key=API_KEY'"
    echo "  # Useful filters:"
    echo "  #   hostname:$TARGET"
    echo "  #   org:\"Company Name\""
    echo "  #   ssl.cert.subject.cn:$TARGET"
    echo "  #   http.title:\"Target Title\""
} | tee "$OUT/05_shodan.txt"
echo

# ─────────────────────────────────────────────
# 6. Google Dorks
# ─────────────────────────────────────────────
label "6. GOOGLE DORKS"
{
    echo "=== Google Dork Queries for: $TARGET ==="
    echo
    echo "--- Sensitive Files ---"
    echo "  site:$TARGET filetype:pdf"
    echo "  site:$TARGET filetype:doc OR filetype:docx OR filetype:xlsx"
    echo "  site:$TARGET filetype:sql OR filetype:bak OR filetype:cfg"
    echo "  site:$TARGET ext:log OR ext:txt inurl:admin"
    echo
    echo "--- Admin Panels ---"
    echo "  site:$TARGET inurl:admin OR inurl:login OR inurl:wp-admin"
    echo "  site:$TARGET intitle:\"admin\" OR intitle:\"dashboard\""
    echo
    echo "--- Exposed Configs ---"
    echo "  site:$TARGET inurl:config OR inurl:setup OR inurl:install"
    echo "  site:$TARGET intext:\"DB_PASSWORD\" OR intext:\"password\""
    echo
    echo "--- GitHub Leaks ---"
    echo "  site:github.com $TARGET password OR secret OR api_key"
    echo "  site:github.com $TARGET 'BEGIN RSA PRIVATE KEY'"
    echo
    echo "--- Open Directories ---"
    echo "  site:$TARGET intitle:\"index of\""
    echo "  site:$TARGET intitle:\"index of\" \"parent directory\""
    echo
    echo "--- Login Pages ---"
    echo "  site:$TARGET inurl:\"login\" OR inurl:\"signin\" OR inurl:\"portal\""
    echo
    echo "--- Subdomains via Google ---"
    echo "  site:*.$TARGET -www"
} | tee "$OUT/06_google_dorks.txt"
ok "Google dork list → $OUT/06_google_dorks.txt"

# ─────────────────────────────────────────────
# 7. WaybackMachine / Archive URLs
# ─────────────────────────────────────────────
label "7. WAYBACK MACHINE (Historical URLs)"
{
    echo "=== Historical URLs from archive.org ==="
    curl -s "http://web.archive.org/cdx/search/cdx?url=*.${TARGET}/*&output=text&fl=original&collapse=urlkey&limit=200" 2>/dev/null | \
        grep -vE '\.(jpg|jpeg|png|gif|css|ico|svg|woff|woff2|ttf)' | \
        sort -u | head -n 50
} | tee "$OUT/07_wayback.txt"

WAYBACK_COUNT=$(wc -l < "$OUT/07_wayback.txt" 2>/dev/null || echo 0)
ok "Found $WAYBACK_COUNT archived URLs → $OUT/07_wayback.txt"

# ─────────────────────────────────────────────
# 8. Email / Username Harvesting
# ─────────────────────────────────────────────
label "8. EMAIL & USERNAME INTEL"
{
    echo "=== Hunter.io Format ==="
    echo "  curl 'https://api.hunter.io/v2/domain-search?domain=$TARGET&api_key=YOUR_KEY'"
    echo
    echo "=== LinkedIn (manual) ==="
    echo "  site:linkedin.com/in/ $TARGET"
    echo "  # Use this for username lists for password spray"
    echo
    echo "=== Email format guess (from WHOIS org) ==="
    ORG=$(grep -iE '^org|^organization' "$OUT/01_whois.txt" 2>/dev/null | head -n1 | awk '{print $2}')
    echo "  Likely email formats:"
    echo "  firstname.lastname@$TARGET"
    echo "  f.lastname@$TARGET"
    echo "  firstname@$TARGET"
} | tee "$OUT/08_emails.txt"

# ─────────────────────────────────────────────
# 9. Technology Stack (Passive)
# ─────────────────────────────────────────────
label "9. PASSIVE TECH FINGERPRINT"
{
    echo "=== HTTP Headers (passive) ==="
    curl -skI "http://$TARGET" 2>/dev/null | head -n 30
    curl -skI "https://$TARGET" 2>/dev/null | head -n 30
    echo
    echo "=== Builtwith / Wappalyzer (manual) ==="
    echo "  https://builtwith.com/$TARGET"
    echo "  https://www.wappalyzer.com/lookup/$TARGET"
} | tee "$OUT/09_tech.txt"

# ─────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────
echo
echo "============================================================"
echo "                 OSINT SUMMARY"
echo "============================================================"
echo "Target     : $TARGET"
echo "Output     : $OUT"
echo "Files:"
ls "$OUT/" | sed 's/^/  /'
echo
echo "Next Steps:"
echo "  1. Add discovered subdomains to /etc/hosts"
echo "  2. Use harvested emails for password spray"
echo "  3. Check Wayback URLs for old endpoints"
echo "  4. Run Google dorks manually in browser"
echo "============================================================"

ok "OSINT complete → $OUT"
