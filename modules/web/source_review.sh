#!/usr/bin/env bash
# CPENT Toolkit - Source Code Review Helper
# Authorized assessment/lab environments only.
# Static analysis only; never executes reviewed code.

set -u
set -o pipefail

SRC="${1:-}"
OUT="${2:-}"

if [[ -z "$SRC" || -z "$OUT" ]]; then
    echo "Usage: $0 <SOURCE_DIRECTORY> <OUTPUT_DIRECTORY>"
    exit 1
fi

if [[ ! -d "$SRC" ]]; then
    echo "[!] Source directory does not exist: $SRC"
    exit 1
fi

mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }
warn(){ echo -e "${YELLOW}[!]${NC} $1"; }

log "Discovering source/configuration files..."

find "$SRC" -type f \
  \( -name '*.py' -o -name '*.php' -o -name '*.js' -o -name '*.ts' \
  -o -name '*.java' -o -name '*.jsp' -o -name '*.asp' -o -name '*.aspx' \
  -o -name '*.rb' -o -name '*.go' -o -name '*.rs' -o -name '*.env' \
  -o -name '*.ini' -o -name '*.conf' -o -name '*.config' -o -name '*.json' \
  -o -name '*.yaml' -o -name '*.yml' -o -name '*.xml' \) \
  -print 2>/dev/null | sort -u > "$OUT/files.txt"

FILE_COUNT="$(wc -l < "$OUT/files.txt" 2>/dev/null || echo 0)"
log "Files discovered: $FILE_COUNT"

log "Searching for source-review indicators..."

grep -RniE \
  'subprocess|os\.system|os\.popen|shell[[:space:]]*=[[:space:]]*True|child_process|exec\(|spawn\(|system\(|Runtime\.getRuntime|cursor\.execute|mysqli_query|PDO|sequelize\.query|requests\.|urllib|axios|fetch\(|pickle|unserialize|yaml\.load|ObjectInputStream|deserialize|eval\(|render_template|Template\(|include\(|require\(|file_get_contents|file_put_contents|upload|multipart|filename|redirect\(|Location:|next=|return=|callback=|target=|password|passwd|secret|api[_-]?key|access[_-]?key|token|private[_-]?key|credential|debug=True|DEBUG' \
  "$SRC" 2>/dev/null | head -n 5000 > "$OUT/indicator_hits.txt" || true

log "Extracting endpoint/URL indicators..."

grep -RhoE \
  'https?://[^" <>()]+|/[A-Za-z0-9_.~%/-]+(\?[A-Za-z0-9_.=&%-]+)?' \
  "$SRC" 2>/dev/null |
  sort -u | head -n 5000 > "$OUT/endpoints.txt" || true

log "Looking for possible hardcoded secret assignments..."

grep -RniE \
  '(password|passwd|secret|api[_-]?key|access[_-]?key|token)[[:space:]]*[:=][[:space:]]*["'\''][^"'\'']{4,}["'\'']' \
  "$SRC" 2>/dev/null | head -n 2000 > "$OUT/possible_secrets.txt" || true

cat > "$OUT/manual_review.md" <<'EOF'
# Source Review Checklist

Automated matches are review leads, not confirmed vulnerabilities.

## Application
- Identify framework and startup file.
- Identify routes/endpoints.
- Identify authentication/session handling.
- Identify upload/download functionality.

## Input → sink
Trace user-controlled input into:
- database queries
- OS commands
- file operations
- template rendering
- URL/network requests
- deserialization
- redirects

## SSRF
- Does the server make outbound requests?
- How are destination hosts validated?
- Are private/internal destinations blocked?
- Are redirects followed?

## File upload
- Extension validation
- MIME/content validation
- Filename handling
- Storage location
- Executability
- Server-side processing/conversion

## Secrets
- Configuration files
- Environment variables
- Hardcoded credentials
- API keys/tokens
- Backups/source archives

## Validation
- Confirm the exact code path.
- Reproduce safely in scope.
- Record evidence and impact.
EOF

{
  echo "SOURCE REVIEW SUMMARY"
  echo "====================="
  echo "Source: $SRC"
  echo "Date: $(date)"
  echo "Files: $FILE_COUNT"
  echo
  echo "Indicator matches:"
  cat "$OUT/indicator_hits.txt"
  echo
  echo "Endpoint indicators:"
  cat "$OUT/endpoints.txt"
  echo
  echo "Possible secret assignments:"
  cat "$OUT/possible_secrets.txt"
  echo
  echo "Manual checklist: $OUT/manual_review.md"
  echo
  echo "Static matches are not proof of vulnerabilities."
} > "$OUT/SOURCE_REVIEW_SUMMARY.txt"

ok "Source review completed: $OUT"