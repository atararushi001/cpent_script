#!/usr/bin/env bash
# CPENT Toolkit - Finding Tracker
# Creates a structured template; no exploitation.
set -u
OUT="${1:-./reports}"; mkdir -p "$OUT"
FILE="$OUT/findings.csv"
if [[ ! -f "$FILE" ]]; then
  echo 'ID,Title,Asset,Port,Endpoint,Evidence,Severity,Status,Remediation,Notes' > "$FILE"
fi
TEMPLATE="$OUT/finding_template.md"
cat > "$TEMPLATE" <<'EOF'
# Finding

## Title
[Short vulnerability title]

## Asset
Host/IP:
Port:
URL/Endpoint:

## Evidence
- Request/command:
- Response/output:
- Screenshot/evidence file:

## Impact
[What can an attacker do?]

## Severity
[Informational / Low / Medium / High / Critical]

## Validation
[How was the finding confirmed?]

## Remediation
[Recommended fix]

## References
[CVE/CWE/vendor documentation if applicable]
EOF
echo "[+] Finding tracker ready: $OUT"
