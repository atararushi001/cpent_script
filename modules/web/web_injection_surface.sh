#!/usr/bin/env bash
# CPENT Toolkit - Web Injection Surface Mapper
# Authorized web assessment environments only.
# Maps likely input surfaces; does not send attack payloads.

set -u
set -o pipefail

TARGET="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$TARGET" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET> <TARGET_DIRECTORY>"
    exit 1
fi

OUT="$TARGET_DIR/web/19_injection_surface"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }

log "Collecting discovered parameters..."

{
    cat "$TARGET_DIR/web/07_crawl/parameters.txt" 2>/dev/null || true
    grep -RhoE '[?&][A-Za-z0-9_.-]+=' "$TARGET_DIR/web" 2>/dev/null |
        sed 's/^[?&]//' | sed 's/=$//' || true
} | sort -fu > "$OUT/parameters.txt"

log "Classifying input names..."

{
    echo "SQL/DB-like:"
    grep -Ei 'id|uid|user|account|query|search|sort|order|filter|page|limit|offset|sql' "$OUT/parameters.txt" 2>/dev/null || true
    echo
    echo "File/path-like:"
    grep -Ei 'file|path|folder|dir|filename|template|include|download|document|attachment' "$OUT/parameters.txt" 2>/dev/null || true
    echo
    echo "URL/redirect-like:"
    grep -Ei 'url|uri|host|domain|redirect|next|return|callback|dest|target' "$OUT/parameters.txt" 2>/dev/null || true
    echo
    echo "Command-like:"
    grep -Ei 'cmd|command|exec|execute|ping|host|ip' "$OUT/parameters.txt" 2>/dev/null || true
    echo
    echo "Markup/rendering-like:"
    grep -Ei 'q|query|search|name|comment|message|title|body|content|html|template' "$OUT/parameters.txt" 2>/dev/null || true
} > "$OUT/input_classes.txt"

{
    grep -RhiE \
        'POST|PUT|PATCH|DELETE|GET|/api/|/graphql|upload|download|file|admin|search|filter' \
        "$TARGET_DIR/web/07_crawl" \
        "$TARGET_DIR/web/09_api" \
        "$TARGET_DIR/web/08_javascript" \
        2>/dev/null | head -n 3000 || true
} > "$OUT/endpoint_methods.txt"

cat > "$OUT/manual_testing_matrix.md" <<'EOF'
# Web Injection Manual Testing Matrix

| Surface | What to validate manually |
|---|---|
| SQL/DB | Is input used in a database query? |
| XSS/HTML | Is input reflected/stored into HTML or DOM? |
| Path traversal | Can file/path inputs escape intended directories? |
| LFI/RFI | Does a file/include parameter select server resources? |
| SSRF | Can a URL/host input cause server-side requests? |
| Command injection | Is input passed to a shell/command? |
| SSTI | Is input evaluated as a server-side template? |
| File upload | What extension, MIME and storage controls exist? |
| Redirect | Can redirect parameters influence destinations? |
| IDOR/BOLA | Can object identifiers cross authorization boundaries? |

Use only endpoints explicitly in scope.
EOF

{
    echo "WEB INJECTION SURFACE SUMMARY"
    echo "Target: $TARGET"
    echo "Date: $(date)"
    echo
    cat "$OUT/input_classes.txt"
    echo
    cat "$OUT/endpoint_methods.txt"
} > "$OUT/WEB_INJECTION_SURFACE_SUMMARY.txt"

ok "Web injection surface mapping completed: $OUT"