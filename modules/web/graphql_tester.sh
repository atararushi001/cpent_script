#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - GraphQL Security Auditor & Introspection Extractor
#
# Usage:
#   ./graphql_tester.sh <TARGET_URL> [OUTPUT_DIR]
#
# Examples:
#   ./graphql_tester.sh "http://10.10.10.10"
#   ./graphql_tester.sh "http://10.10.10.10/api/graphql" ./gql_out
#
# Authorized lab/assessment environments only.
# ============================================================

set -u

TARGET_URL="${1:-}"
OUT="${2:-/tmp/graphql_$(date +%s)}"

if [[ -z "$TARGET_URL" ]]; then
    echo "Usage: $0 <TARGET_URL_OR_ENDPOINT> [OUTPUT_DIR]"
    echo "  Example: $0 'http://10.10.10.10'"
    echo "  Example: $0 'http://10.10.10.10/graphql' ./graphql_results"
    exit 1
fi

mkdir -p "$OUT"

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[*]${NC} $1"; }
hit()  { echo -e "${RED}[!!!]${NC} $1"; }
label(){ echo -e "\n${CYAN}━━━ $1 ━━━${NC}"; }

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║          GRAPHQL SECURITY AUDITOR & EXTRACTOR           ║"
echo "║    Discovery | Introspection | Batching | Injection     ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Target : $TARGET_URL"
echo "Output : $OUT"
echo

# ─────────────────────────────────────────────
# 1. Common GraphQL Endpoints Discovery
# ─────────────────────────────────────────────
label "1. GRAPHQL ENDPOINT PROBING"

ENDPOINTS=(
    "/graphql"
    "/graphiql"
    "/api/graphql"
    "/v1/graphql"
    "/v2/graphql"
    "/api/v1/graphql"
    "/graphql/console"
    "/graphql-devtools"
    "/explorer"
    "/altair"
    "/playground"
    "/query"
)

FOUND_ENDPOINT=""

# Strip trailing slash from BASE
BASE_URL="${TARGET_URL%/}"

# If user provided direct endpoint
if [[ "$BASE_URL" =~ /graphql|/api/|/query ]]; then
    info "Testing user-specified endpoint: $BASE_URL"
    RES=$(curl -sk -X POST -H "Content-Type: application/json" -d '{"query":"{__typename}"}' "$BASE_URL" 2>/dev/null)
    if echo "$RES" | grep -qiE 'data|__typename|errors'; then
        hit "GraphQL Active Endpoint Confirmed: $BASE_URL"
        FOUND_ENDPOINT="$BASE_URL"
    fi
fi

if [[ -z "$FOUND_ENDPOINT" ]]; then
    info "Probing $((${#ENDPOINTS[@]})) known GraphQL endpoints..."
    for ep in "${ENDPOINTS[@]}"; do
        URL="${BASE_URL}${ep}"
        # Test with standard query probe
        RES=$(curl -sk --max-time 5 -X POST -H "Content-Type: application/json" -d '{"query":"{__typename}"}' "$URL" 2>/dev/null)
        GET_RES=$(curl -sk --max-time 5 "${URL}?query=\{__typename\}" 2>/dev/null)

        if echo "$RES $GET_RES" | grep -qiE 'data|__typename|errors|GraphQL'; then
            hit "FOUND GRAPHQL ENDPOINT: $URL"
            FOUND_ENDPOINT="$URL"
            break
        elif curl -sk --max-time 5 -I "$URL" 2>/dev/null | grep -qi "200 OK\|GraphiQL"; then
            hit "FOUND GRAPHQL UI / CONSOLE: $URL"
            FOUND_ENDPOINT="$URL"
            break
        fi
    done
fi

if [[ -z "$FOUND_ENDPOINT" ]]; then
    warn "No standard GraphQL endpoint responded automatically."
    FOUND_ENDPOINT="${BASE_URL}/graphql"
    info "Defaulting to: $FOUND_ENDPOINT"
fi

echo

# ─────────────────────────────────────────────
# 2. Introspection Query (Schema Dump)
# ─────────────────────────────────────────────
label "2. INTROSPECTION QUERY (SCHEMA EXTRACTION)"

INTROSPECTION_PAYLOAD='{"query":"query IntrospectionQuery { __schema { queryType { name } mutationType { name } types { ...FullType } directives { name description locations args { ...InputValue } } } } fragment FullType on __Type { kind name description fields(includeDeprecated: true) { name description args { ...InputValue } type { ...TypeRef } isDeprecated deprecationReason } inputFields { ...InputValue } interfaces { ...TypeRef } enumValues(includeDeprecated: true) { name description isDeprecated deprecationReason } possibleTypes { ...TypeRef } } fragment InputValue on __InputValue { name description type { ...TypeRef } defaultValue } fragment TypeRef on __Type { kind name ofType { kind name ofType { kind name ofType { kind name ofType { kind name ofType { kind name ofType { kind name ofType { kind name } } } } } } } }"}'

SCHEMA_FILE="$OUT/schema.json"
RESPONSE=$(curl -sk --max-time 15 -X POST \
    -H "Content-Type: application/json" \
    -d "$INTROSPECTION_PAYLOAD" \
    "$FOUND_ENDPOINT" 2>/dev/null)

if echo "$RESPONSE" | grep -qi "__schema"; then
    hit "INTROSPECTION ENABLED! Full schema successfully dumped."
    echo "$RESPONSE" > "$SCHEMA_FILE"
    ok "Saved raw schema JSON to: $SCHEMA_FILE"

    # Extract available queries and mutations
    python3 - << 'PYEOF' "$SCHEMA_FILE" "$OUT"
import json, sys

try:
    with open(sys.argv[1], 'r') as f:
        data = json.load(f)
    schema = data.get('data', {}).get('__schema', {})
    types = schema.get('types', [])

    queries = []
    mutations = []

    for t in types:
        name = t.get('name', '')
        if name == 'Query':
            for f in t.get('fields', []) or []:
                queries.append(f.get('name'))
        elif name == 'Mutation':
            for f in t.get('fields', []) or []:
                mutations.append(f.get('name'))

    with open(f"{sys.argv[2]}/extracted_queries.txt", 'w') as f:
        f.write('\n'.join(queries))
    with open(f"{sys.argv[2]}/extracted_mutations.txt", 'w') as f:
        f.write('\n'.join(mutations))

    print(f"[+] Discovered {len(queries)} Query fields and {len(mutations)} Mutation actions.")
except Exception as e:
    print(f"[-] Parsing failed: {e}")
PYEOF

    echo "--- Top Available Queries ---"
    head -n 15 "$OUT/extracted_queries.txt" 2>/dev/null || true
    echo "--- Top Available Mutations ---"
    head -n 15 "$OUT/extracted_mutations.txt" 2>/dev/null || true
else
    warn "Introspection appears disabled (standard defense)."
    info "Testing field suggestion leak (error-based enum)..."

    # Field suggestion leak
    SUGG_RES=$(curl -sk -X POST -H "Content-Type: application/json" -d '{"query":"{ user { passwrd } }"}' "$FOUND_ENDPOINT" 2>/dev/null)
    if echo "$SUGG_RES" | grep -qi "Did you mean"; then
        hit "Field suggestion leak enabled (Did you mean...):"
        echo "$SUGG_RES" | grep -oP 'Did you mean [^"]+' | head -n 5
    fi
fi
echo

# ─────────────────────────────────────────────
# 3. Query Batching & Brute-Force Check
# ─────────────────────────────────────────────
label "3. QUERY BATCHING VULNERABILITY AUDIT"
info "Testing array-based and alias-based query batching..."

# Array Batching
BATCH_PAYLOAD='[{"query":"{__typename}"},{"query":"{__typename}"},{"query":"{__typename}"}]'
BATCH_RES=$(curl -sk -X POST -H "Content-Type: application/json" -d "$BATCH_PAYLOAD" "$FOUND_ENDPOINT" 2>/dev/null)

if echo "$BATCH_RES" | grep -o "__typename" | wc -l | grep -qv '^0$'; then
    hit "ARRAY BATCHING SUPPORTED! Enables rate-limit bypass and mass brute-force attacks."
fi

# Alias Batching
ALIAS_PAYLOAD='{"query":"{ a:__typename b:__typename c:__typename }"}'
ALIAS_RES=$(curl -sk -X POST -H "Content-Type: application/json" -d "$ALIAS_PAYLOAD" "$FOUND_ENDPOINT" 2>/dev/null)

if echo "$ALIAS_RES" | grep -qi '"a":.*"b":.*"c":'; then
    hit "ALIAS-BASED BATCHING SUPPORTED!"
fi
echo

# ─────────────────────────────────────────────
# 4. GraphQL Injection & Bypass Guide
# ─────────────────────────────────────────────
label "4. GRAPHQL ATTACK REFERENCE GUIDE"
cat << 'REFEOF'
  [1] Schema Visualization:
    # Convert schema.json to visual documentation:
    npx -y @2fd/graphdoc -s ./schema.json -o ./graphql_docs

  [2] Clairvoyance (Extract schema when introspection is disabled):
    python3 -m pip install clairvoyance
    clairvoyance http://target.com/graphql -o schema_recovered.json

  [3] SQL Injection via GraphQL Argument:
    query { user(id: "1' OR '1'='1--") { id, username, email } }

  [4] InQL Scanner (Burp Extension / CLI):
    inql -t http://target.com/graphql

  [5] Circular Query / Denial of Service:
    query { author { posts { author { posts { author { id } } } } } }
REFEOF

echo
ok "GraphQL security evaluation completed → $OUT"
