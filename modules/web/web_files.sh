#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Web Sensitive File / Backup Discovery
#
# Usage:
#   ./web_files.sh <TARGET> <TARGET_DIRECTORY>
#
# Authorized penetration-testing / exam environments only.
# Discovery only - no exploitation and no credential guessing.
# ============================================================

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

WEB_DIR="$TARGET_DIR/web/04_files"
mkdir -p "$WEB_DIR"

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
echo "              WEB SENSITIVE FILE DISCOVERY"
echo "============================================================"
echo -e "${NC}"

echo "Target: $TARGET"
echo "Output: $WEB_DIR"
echo

URLS="$TARGET_DIR/web/01_discovery/url_candidates.txt"

if [[ ! -s "$URLS" ]]; then
    URLS="$WEB_DIR/url_candidates.txt"
    cat > "$URLS" <<EOF
http://$TARGET/
https://$TARGET/
http://$TARGET:8000/
http://$TARGET:8080/
https://$TARGET:8443/
EOF
    warn "No discovery URL list found; using common URL candidates."
fi

# ------------------------------------------------------------
# Common sensitive files
# ------------------------------------------------------------

FILES=(
    ".git/HEAD"
    ".git/config"
    ".git/description"
    ".env"
    ".env.example"
    ".env.local"
    ".env.production"
    "robots.txt"
    "sitemap.xml"
    "security.txt"
    ".well-known/security.txt"
    "crossdomain.xml"
    "clientaccesspolicy.xml"
    "phpinfo.php"
    "info.php"
    "server-status"
    "server-info"
    "composer.json"
    "composer.lock"
    "package.json"
    "package-lock.json"
    "yarn.lock"
    "pnpm-lock.yaml"
    "Dockerfile"
    "docker-compose.yml"
    "docker-compose.yaml"
    ".dockerignore"
    ".htaccess"
    "web.config"
)

# ------------------------------------------------------------
# Common backup/archive/config suffixes
# ------------------------------------------------------------

SUFFIXES=(
    ".bak"
    ".backup"
    ".old"
    ".orig"
    ".save"
    ".swp"
    "~"
    ".zip"
    ".tar"
    ".tar.gz"
    ".tgz"
    ".gz"
    ".7z"
    ".rar"
    ".sql"
    ".sql.gz"
)

# ------------------------------------------------------------
# Probe using HEAD, then GET only for small response metadata
# ------------------------------------------------------------

if ! command -v curl >/dev/null 2>&1; then
    warn "curl is not installed."
    exit 1
fi

log "Checking common sensitive files..."

COMMON_OUT="$WEB_DIR/common_files.txt"
: > "$COMMON_OUT"

while IFS= read -r BASE; do
    [[ -z "$BASE" ]] && continue
    BASE="${BASE%/}"

    for FILE in "${FILES[@]}"; do
        URL="$BASE/$FILE"

        RESPONSE="$(
            curl \
                -k \
                -sS \
                -I \
                -L \
                --max-redirs 2 \
                --max-time 6 \
                "$URL" 2>/dev/null |
            tr -d '\r' |
            grep -Ei '^HTTP/|^content-length:|^content-type:|^location:|^server:' |
            head -n 10
        )" || true

        STATUS="$(printf '%s\n' "$RESPONSE" | grep -E '^HTTP/' | tail -n 1 | awk '{print $2}')"

        case "$STATUS" in
            200|206|204|301|302|307|308|401|403)
                {
                    echo "URL: $URL"
                    echo "$RESPONSE"
                    echo
                } >> "$COMMON_OUT"
                ;;
        esac
    done

done < "$URLS"

ok "Common-file checks saved."

# ------------------------------------------------------------
# Backup suffix checks for common application files
# ------------------------------------------------------------

log "Checking common backup/config variants..."

BACKUP_OUT="$WEB_DIR/backup_candidates.txt"
: > "$BACKUP_OUT"

BASE_FILES=(
    "index"
    "index.php"
    "index.html"
    "config"
    "config.php"
    "database"
    "database.php"
    "db"
    "app"
    "application"
    "settings"
    "web"
    "backup"
)

while IFS= read -r BASE; do
    [[ -z "$BASE" ]] && continue
    BASE="${BASE%/}"

    for NAME in "${BASE_FILES[@]}"; do
        for SUFFIX in "${SUFFIXES[@]}"; do
            URL="$BASE/$NAME$SUFFIX"

            RESPONSE="$(
                curl \
                    -k \
                    -sS \
                    -I \
                    -L \
                    --max-redirs 2 \
                    --max-time 5 \
                    "$URL" 2>/dev/null |
                tr -d '\r' |
                grep -Ei '^HTTP/|^content-length:|^content-type:|^location:' |
                head -n 8
            )" || true

            STATUS="$(printf '%s\n' "$RESPONSE" | grep -E '^HTTP/' | tail -n 1 | awk '{print $2}')"

            case "$STATUS" in
                200|206|301|302|307|308|401|403)
                    {
                        echo "URL: $URL"
                        echo "$RESPONSE"
                        echo
                    } >> "$BACKUP_OUT"
                    ;;
            esac
        done
    done

done < "$URLS"

ok "Backup candidate checks saved."

# ------------------------------------------------------------
# Interesting path extraction
# ------------------------------------------------------------

log "Creating file-discovery index..."

INDEX="$WEB_DIR/file_index.txt"

{
    echo "============================================================"
    echo "WEB FILE DISCOVERY INDEX"
    echo "============================================================"
    echo
    echo "Potentially interesting responses:"
    echo

    grep -Ei \
        'URL:|HTTP/[0-9.]+[[:space:]]+(200|206|301|302|307|308|401|403)' \
        "$COMMON_OUT" "$BACKUP_OUT" \
        2>/dev/null |
        head -n 500 || true

} > "$INDEX"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

SUMMARY="$WEB_DIR/WEB_FILES_SUMMARY.txt"

{
    echo "============================================================"
    echo "             WEB SENSITIVE FILE DISCOVERY SUMMARY"
    echo "============================================================"
    echo "Target: $TARGET"
    echo "Date  : $(date)"
    echo
    echo "Potentially interesting files:"
    cat "$INDEX" 2>/dev/null || true
    echo
    echo "IMPORTANT:"
    echo "HTTP status alone does not prove sensitive data exposure."
    echo "Manually inspect authorized findings and verify content."
    echo
    echo "Collected files:"
    find "$WEB_DIR" \
        -maxdepth 1 \
        -type f \
        -printf '%f\n' 2>/dev/null |
        sort
    echo
    echo "============================================================"

} > "$SUMMARY"

ok "Web sensitive-file discovery completed."
ok "Results saved to: $WEB_DIR"

echo